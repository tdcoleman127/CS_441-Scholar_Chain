package edu.uic.cs441.scholarchain.rag

import edu.uic.cs441.scholarchain.core.model.*
import edu.uic.cs441.scholarchain.rag.embedding.{Embedder, HashedBagOfTokensEmbedder}
import edu.uic.cs441.scholarchain.rag.eval.RankingMetrics
import edu.uic.cs441.scholarchain.rag.runtime.*
import edu.uic.cs441.scholarchain.rag.semantic.*
import edu.uic.cs441.scholarchain.storage.RetryPolicy
import edu.uic.cs441.scholarchain.storage.fakes.*
import edu.uic.cs441.scholarchain.storage.kv.RunLedgerTable
import edu.uic.cs441.scholarchain.storage.vectors.{EmbeddingIngestion, SemanticSummary, VectorIndex}
import java.util.Locale
import scala.io.Source

/**
 * Offline ranked-retrieval evaluation (retrieval-benchmark-v1, ranking-metrics-v1) over the
 * RuntimeFixtures graph and a fixture text corpus. Three modes run through the existing code paths:
 *
 *   - graph: planner, resolver, [[GraphRetriever]], then [[EvidenceBuilder.build]] with an empty
 *     semantic context. The ranking is the bundle's graph facts in retrieval order, each projected
 *     to its researcher IDs (an edge gives both endpoints).
 *   - vector: [[SemanticStage]] over the researcher-profile index (in-memory vector store, fake
 *     hashed bag-of-tokens embedder). The ranking is the context items' entity IDs in distance
 *     order.
 *   - fused: the runtime's existing fusion, exactly as [[GraphRagPipeline]] builds the bundle:
 *     graph facts first, then the semantic items kept in the bundle. There is no score fusion in
 *     the runtime. Semantic retrieval runs only after the planner and the resolver succeed, as in
 *     the pipeline, so a question the planner refuses has an empty fused ranking.
 *
 * Subjects named in a question are removed from every ranking. Nothing here tunes retrieval: the
 * planner, limits, bounds, and fusion are the runtime defaults; the semantic top-K is 10, the
 * largest K evaluated and the stage's own clamp maximum. Rankings and metrics are printed as
 * greppable `RETRIEVAL-RANK` and `RETRIEVAL-EVAL` lines.
 */
class RetrievalBenchmarkSuite extends munit.FunSuite:
  import RuntimeFixtures.*
  import RagFixtures.researcher

  val BenchmarkVersion: String = "retrieval-benchmark-v1"
  val SemanticTopK: Int        = 10
  val Ks: List[Int]            = List(1, 3, 5, 10)
  val Modes: List[String]      = List("graph", "vector", "fused")

  // ---- benchmark file ---------------------------------------------------------------------------

  final case class BWork(id: String, year: Int, authors: List[String], title: String)
  final case class BQuestion(qid: String, rule: String, params: String, text: String)
  final case class Benchmark(
      works: List[BWork],
      questions: List[BQuestion],
      labels: Map[String, Map[String, Int]]
  )

  def anchorId(anchor: String): String = researcher(s"homepages/$anchor")

  lazy val benchmark: Benchmark =
    val src   = Source.fromResource(s"$BenchmarkVersion.txt")(using scala.io.Codec.UTF8)
    val lines =
      try src.getLines().toList
      finally src.close()
    val rows  = lines.map(_.trim).filter(l => l.nonEmpty && !l.startsWith("#")).map(_.split('|'))
    val works = rows.collect { case Array("work", id, year, authors, title) =>
      BWork(id, year.toInt, authors.split(',').toList.map(_.trim), title)
    }
    val questions = rows.collect { case Array("q", qid, rule, params, text) =>
      BQuestion(qid, rule, params, text)
    }
    val rels = rows.collect { case Array("rel", qid, anchor, grade) =>
      (qid, anchorId(anchor), grade.toInt)
    }
    val known = Set("work", "q", "rel")
    assert(rows.forall(r => known.contains(r(0))), "unknown row type in the benchmark file")
    assertEquals(works.size + questions.size + rels.size, rows.size, "malformed benchmark row")
    Benchmark(
      works,
      questions,
      rels.groupBy(_._1).view.mapValues(_.map((_, id, g) => id -> g).toMap).toMap
    )

  def subjects(q: BQuestion): List[String] = q.rule match
    case "R-COAUTH" | "R-COMMUNITY" => List(anchorId(q.params))
    case "R-PATH"                   => q.params.split(',').toList.map(a => anchorId(a.trim))
    case _                          => Nil

  // ---- ground-truth labels (independent of every retriever) ------------------------------------

  private val inW  = edges.filter(_.window == W)
  private val outW = edges.filter(_.window != W)

  private def nbrs(es: List[CoauthorEdge], x: String): Set[String] = es.collect {
    case e if e.researcherLow == x  => e.researcherHigh
    case e if e.researcherHigh == x => e.researcherLow
  }.toSet

  private def wN(x: String): Set[String] = nbrs(inW, x)

  private def distances(from: String): Map[String, Int] =
    Iterator
      .iterate((Map(from -> 0), Set(from))) { (seen, frontier) =>
        val next = frontier.flatMap(wN) -- seen.keySet
        val d    = seen.values.max + 1
        (seen ++ next.map(_ -> d), next)
      }
      .dropWhile(_._2.nonEmpty)
      .next()
      ._1

  /** Labels by the rule named on the question line (see the benchmark file header). */
  def deriveLabels(q: BQuestion, works: List[BWork]): Map[String, Int] =
    val graded: (Set[String], Set[String]) = q.rule match
      case "R-COAUTH" =>
        val x = anchorId(q.params)
        (wN(x), nbrs(outW, x) -- wN(x))
      case "R-PATH" =>
        val (a, b) = subjects(q) match
          case List(x, y) => (x, y)
          case other      => fail(s"${q.qid}: R-PATH needs two subjects, got $other")
        val (da, db) = (distances(a), distances(b))
        val d        = da.getOrElse(b, Int.MaxValue)
        assert(d <= MaxPathHops, s"${q.qid}: no path within $MaxPathHops hops")
        val interior = da.keySet.filter(v => v != a && v != b && db.get(v).exists(da(v) + _ == d))
        (interior, (wN(a) ++ wN(b)) -- interior)
      case "R-BRIDGE" =>
        (
          graphMetrics.filter(r => r.window == W && r.distinctCommunitiesTouched > 1)
            .map(_.researcherId).toSet,
          Set.empty
        )
      case "R-TOPN" =>
        val (n, wire) = q.params.split(',').toList match
          case List(nS, w) => (nS.trim.toInt, w)
          case _           => fail(s"${q.qid}: R-TOPN needs n,metric")
        val values = metrics.filter(_.window == W).flatMap(m =>
          m.metrics.find(_.metric.wire == wire.trim).map(v => m.researcherId -> v.value)
        )
        val sorted = values.map(_._2).sorted(Ordering[Double].reverse)
        val vn     = sorted(n - 1)
        val v2n    = sorted.lift(2 * n - 1).getOrElse(sorted.last)
        val top    = values.filter(_._2 >= vn).map(_._1).toSet
        (top, values.filter(_._2 >= v2n).map(_._1).toSet -- top)
      case "R-COMMUNITY" =>
        val x       = anchorId(q.params)
        val comm    = graphMetrics.find(r => r.researcherId == x && r.window == W).get.communityId
        val members = graphMetrics.filter(r => r.window == W && r.communityId == comm)
          .map(_.researcherId).toSet
        (members, wN(x) -- members)
      case "R-TOPIC" =>
        val phrase  = q.params.toLowerCase(Locale.ROOT)
        val authors = works.filter(_.title.toLowerCase(Locale.ROOT).contains(phrase))
          .flatMap(_.authors.map(anchorId)).toSet
        (authors, authors.flatMap(wN) -- authors)
      case other => fail(s"${q.qid}: unknown labelling rule $other")
    val (two, one) = (graded._1, graded._2)
    val subj       = subjects(q).toSet
    ((two -- subj).map(_ -> 2) ++ (one -- two -- subj).map(_ -> 1)).toMap

  /** The path bound of R-PATH: the storage template's maximum depth (GraphQueries.MaxPathDepth). */
  private val MaxPathHops = 4

  // ---- retrieval environment (fixture mode only: in-memory stores, fake embedder) ---------------

  def profiles(works: List[BWork]): List[SemanticSummary] =
    researchers.map { r =>
      val id = r.researcherId
      val ws = works.filter(_.authors.map(anchorId).contains(id))
        .map(w => RagFixtures.work(s"conf/bench/${w.id}", w.title, w.year))
      SummaryTemplates.researcherProfile(ResearcherProfileInput(
        r,
        W,
        metrics.find(m => m.researcherId == id && m.window == W),
        inW.filter(e => e.researcherLow == id || e.researcherHigh == id),
        ws,
        names,
        pipelineProv(s"profile/$id")
      )).fold(e => fail(s"profile for $id: $e"), identity)
    }

  final class Harness(works: List[BWork]):
    val objects: InMemoryObjectStore = InMemoryObjectStore()
    loadExports(objects)
    val facts: GraphFacts         = GraphExportReader.load(objects, RagFixtures.runId).toOption.get
    val retriever: GraphRetriever = GraphRetriever(
      InMemoryGraphStore(edges, "graph/coauthor-edges/v1"),
      facts,
      RetrievalConfig(RagFixtures.runId, policy)
    )
    val planner: QueryPlanner = QueryPlanner(PlannerConfig(W))
    val resolver              = ResearcherResolver(facts.researchers)
    val embedder              = HashedBagOfTokensEmbedder()
    val vectors               = InMemoryVectorStore()
    val ingested              =
      EmbeddingIngestion(
        vectors,
        objects,
        RunLedgerTable(InMemoryKeyValueStore(), RetryPolicy.NoRetry),
        100,
        RetryPolicy.NoRetry,
        (_: Long) => ()
      ).ingest(RagFixtures.runId, profiles(works), Embedder.toSupplier(embedder)).toOption.get
    val stage: SemanticStage = SemanticStage(
      SemanticRetriever(vectors, objects, embedder),
      List(VectorIndex.ResearcherProfile),
      SemanticTopK
    )

    def pipeline(withSemantic: Boolean): GraphRagPipeline =
      GraphRagPipeline(
        planner,
        facts,
        retriever,
        Option.when(withSemantic)(stage),
        TemplateSynthesizer,
        () => 0L,
        Some(embedder.modelVersion)
      )

    /** Mirror of the pipeline's private dispatch (checked against it by bundle ID below). */
    private def retrieve(op: PlanOperation[String], w: YearWindow): Either[String, Retrieved] =
      import PlanOperation.*
      op match
        case DirectCoauthors(r, l)       => retriever.coauthors(r, w, l)
        case CollaborationInWindow(a, b) => retriever.collaborationInWindow(a, b, w)
        case ShortestPath(a, b, d, l)    => retriever.shortestPath(a, b, w, d, l)
        case MetricLookup(r, m)          => Right(retriever.metricLookup(r, m, w))
        case MetricRanking(m, l)         => Right(retriever.ranking(m, w, l))
        case CommunityOf(r)              => Right(retriever.community(r, w))
        case ComponentOf(r)              => Right(retriever.component(r, w))
        case Bridges(l)                  => Right(retriever.bridges(w, l))

    private def researchersOf(f: GraphFact): List[String] = f match
      case e: GraphFact.Edge      => List(e.low, e.high)
      case m: GraphFact.Metric    => List(m.researcherId)
      case c: GraphFact.Community => List(c.researcherId)
      case b: GraphFact.Bridge    => List(b.researcherId)
      case c: GraphFact.Component => List(c.researcherId)
      case i: GraphFact.Identity  => List(i.researcherId)

    /** Graph or fused ranking, built the way the pipeline builds its bundle. */
    def bundled(question: String, withSemantic: Boolean): Run =
      planner.plan(question) match
        case PlannerResult.Refused(r)      => Run(Nil, None, s"refused:${r.wire}")
        case PlannerResult.Planned(parsed) =>
          val res    = parsed.operation.subjects.map(m => m -> resolver.resolve(m))
          val failed = res.collectFirst {
            case (_, Resolution.Unknown(_))         => "unknown-researcher"
            case (_, Resolution.Ambiguous(_, _, _)) => "ambiguous-researcher"
          }
          failed match
            case Some(n) => Run(Nil, None, n)
            case None    =>
              val idOf = res.collect { case (m, Resolution.Resolved(_, c)) =>
                m -> c.researcherId
              }.toMap
              val op = parsed.operation.map(idOf)
              if op.subjects.distinct.size != op.subjects.size then
                Run(Nil, None, "same-researcher")
              else
                retrieve(op, parsed.window) match
                  case Left(_)    => Run(Nil, None, "retrieval-failed")
                  case Right(got) =>
                    val ctx =
                      if withSemantic then stage.search(parsed.question) else SemanticStage.empty
                    val b    = EvidenceBuilder.build(got.facts, ctx, facts.releaseRunId)
                    val kept = b.core.items.filter(_.evidenceType == EvidenceType.TextChunk)
                      .map(_.subjectId).toSet
                    val sem = b.semantic.items.filter(i => kept.contains(i.vectorKey))
                      .map(_.entityId)
                    Run(
                      (b.graph.flatMap(g => researchersOf(g.fact)) ++ sem).distinct,
                      Some(b.core.bundleId),
                      got.gap.fold(s"${parsed.operation.wire}")(g => s"gap:${g.wire}")
                    )

    def vector(question: String): Run =
      val ctx = stage.search(question)
      Run(ctx.items.map(_.entityId).distinct, None, s"items=${ctx.items.size}")

    def run(mode: String, q: BQuestion): Run =
      val raw = mode match
        case "graph"  => bundled(q.text, withSemantic = false)
        case "vector" => vector(q.text)
        case "fused"  => bundled(q.text, withSemantic = true)
      raw.copy(ranking = raw.ranking.filterNot(subjects(q).toSet))

  final case class Run(ranking: List[String], bundleId: Option[String], note: String)

  lazy val harness: Harness = Harness(benchmark.works)

  // ---- tests ------------------------------------------------------------------------------------

  test("benchmark labels equal the labels derived mechanically from fixture ground truth") {
    val b = benchmark
    assertEquals(b.questions.size, 12)
    assertEquals(b.questions.map(_.qid).distinct.size, b.questions.size)
    assertEquals(b.labels.keySet -- b.questions.map(_.qid).toSet, Set.empty[String])
    b.questions.foreach { q =>
      val derived = deriveLabels(q, b.works)
      assertEquals(b.labels.getOrElse(q.qid, Map.empty), derived, s"${q.qid} labels")
      assert(derived.values.exists(_ > 0), s"${q.qid} has no relevant item")
      assert(derived.values.forall(g => g >= 1 && g <= 2), s"${q.qid} grade out of range")
    }
  }

  test("fixture vector corpus: one profile per researcher, ingested with the fake embedder") {
    val h = harness
    assertEquals((h.ingested.written, h.ingested.rejected, h.ingested.failed), (10, Nil, Nil))
    assertEquals(h.vectors.count(VectorIndex.ResearcherProfile), 10)
  }

  test("harness bundles are the pipeline's bundles (graph-only and fused)") {
    val h = harness
    for (withSemantic, p) <- List(false -> h.pipeline(false), true -> h.pipeline(true)) do
      benchmark.questions.foreach { q =>
        assertEquals(
          h.bundled(q.text, withSemantic).bundleId,
          p.answer(q.text).audit.bundleId,
          s"${q.qid} semantic=$withSemantic"
        )
      }
  }

  test("RETRIEVAL-EVAL: graph-only, vector-only, and fused rankings at K in {1, 3, 5, 10}") {
    val h            = harness
    val b            = benchmark
    def f(x: Double) = String.format(Locale.ROOT, "%.4f", x)
    val anchorOf     =
      List("alice", "bob", "carol", "dave", "erin", "gina", "frank", "hank", "zhang-1", "zhang-2")
        .map(a => anchorId(a) -> a).toMap
    println(
      s"RETRIEVAL-EVAL-META benchmark=$BenchmarkVersion metrics=${RankingMetrics.Version} " +
        s"embedder=${h.embedder.modelVersion} fusion=${RagVersions.EvidenceBundle}-graph-then-semantic " +
        s"planner=${RagVersions.PlannerRules} semanticTopK=$SemanticTopK questions=${b.questions.size}"
    )
    val runs = for mode <- Modes; q <- b.questions yield (mode, q, h.run(mode, q))
    // Deterministic: a second pass gives identical rankings.
    assertEquals(runs.map(_._3.ranking), runs.map((m, q, _) => h.run(m, q).ranking))
    runs.foreach { (mode, q, r) =>
      println(
        s"RETRIEVAL-RANK mode=$mode qid=${q.qid} note=${r.note} " +
          s"ranking=${r.ranking.map(anchorOf.getOrElse(_, "?")).mkString(",")}"
      )
    }
    def report(tag: String, subset: String, qs: List[BQuestion]): Unit =
      for mode <- Modes; k <- Ks do
        val rows = runs.filter((m, q, _) => m == mode && qs.contains(q)).map { (_, q, r) =>
          val l = b.labels(q.qid)
          (
            RankingMetrics.recallAtK(r.ranking, l, k),
            RankingMetrics.precisionAtK(r.ranking, l, k),
            RankingMetrics.reciprocalRankAtK(r.ranking, l, k),
            RankingMetrics.ndcgAtK(r.ranking, l, k)
          )
        }
        val means = List(rows.map(_._1), rows.map(_._2), rows.map(_._3), rows.map(_._4))
          .map(RankingMetrics.mean)
        means.foreach(m => assert(m >= 0.0 && m <= 1.0))
        println(
          s"$tag${subset}mode=$mode k=$k recall=${f(means(0))} precision=${f(means(1))} " +
            s"mrr=${f(means(2))} ndcg=${f(means(3))} n=${rows.size}"
        )
    report("RETRIEVAL-EVAL ", "", b.questions)
    report(
      "RETRIEVAL-EVAL-SUBSET ",
      "subset=graph-intent ",
      b.questions.filter(_.qid.startsWith("G"))
    )
    report(
      "RETRIEVAL-EVAL-SUBSET ",
      "subset=topic-intent ",
      b.questions.filter(_.qid.startsWith("T"))
    )
  }
