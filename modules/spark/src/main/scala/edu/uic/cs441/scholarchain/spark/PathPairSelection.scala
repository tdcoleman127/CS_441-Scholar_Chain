package edu.uic.cs441.scholarchain.spark

import edu.uic.cs441.scholarchain.core.config.ConfigLoader
import org.apache.spark.sql.{functions as F, DataFrame, SparkSession}
import org.apache.spark.storage.StorageLevel

import java.nio.charset.StandardCharsets.UTF_8
import java.nio.file.{Files, Paths, StandardOpenOption}

/**
 * Deterministic selection of Part B benchmark path pairs (`path-pair-selection-v1`, Phase 16) from
 * one Part A window: `components(researcherId, componentId)` and `coauthor-edges(researcherLow,
 * researcherHigh)`. There is no randomness and no seed. The rule:
 *
 *   1. Rank components by size descending, then `componentId` ascending; L1 to L4 are the first
 *      four.
 *   1. S is the smallest `researcherId` (String order) of L1.
 *   1. Breadth-first search from S over the undirected edges, at most `maxDepth` levels. For each
 *      level d from 1 to `maxDepth`, (S, smallest researcherId at distance exactly d) is expected
 *      `found` at depth d. The search stops at the first empty level.
 *   1. (S, smallest researcherId of L1 not reached within `maxDepth` levels) is expected
 *      `beyond-depth-limit`: its distance is at least `maxDepth + 1`.
 *   1. (S, smallest researcherId of L2) and (smallest of L3, smallest of L4) are expected
 *      `disconnected`.
 *   1. An optional negative control (N, S), where N must not be a researcher of the window, is
 *      expected `endpoint-missing`.
 *
 * A category the graph cannot supply is listed in [[Selection.unavailable]], never forced. Only
 * aggregates reach the driver: at most four component rows and one minimum per query.
 */
object PathPairSelection:

  val RuleVersion = "path-pair-selection-v1"

  final case class Selected(
      label: String,
      sourceId: String,
      targetId: String,
      expectedStatus: String,
      expectedDepth: Option[Int]
  )

  final case class Selection(
      pairs: List[Selected],
      unavailable: List[String],
      researchers: Long,
      edges: Long,
      components: Long,
      rankedComponentSizes: List[Long]
  )

  def select(
      components: DataFrame,
      edges: DataFrame,
      maxDepth: Int,
      negativeControl: Option[String]
  ): Selection =
    require(maxDepth > 0, s"maxDepth must be positive, got $maxDepth")
    val comps = components
      .select(F.col("researcherId"), F.col("componentId"))
      .persist(StorageLevel.MEMORY_AND_DISK)
    try
      val researcherN = comps.count()
      require(researcherN > 0, "no researchers in the window: nothing to select")
      val sizes      = comps.groupBy("componentId").agg(F.count(F.lit(1)).as("n"))
      val componentN = sizes.count()
      val ranked     = sizes
        .orderBy(F.col("n").desc, F.col("componentId").asc)
        .limit(4)
        .collect()
        .toList
        .map(r => (r.getAs[String]("componentId"), r.getAs[Long]("n")))
      def minIn(cid: String): String =
        comps.where(F.col("componentId") === cid).agg(F.min("researcherId")).first().getString(0)
      val l1 = ranked.head._1
      val s  = minIn(l1)
      negativeControl.foreach { n =>
        require(n != s, s"negative control $n equals the source researcher")
        require(
          comps.where(F.col("researcherId") === n).count() == 0L,
          s"negative control $n is a researcher of the window"
        )
      }

      val e     = edges.select(F.col("researcherLow").as("src"), F.col("researcherHigh").as("dst"))
      val edgeN = e.count()
      val adj   = Adjacency.of(e)
      var visited = Checkpointing.cut(
        comps.where(F.col("researcherId") === s).select(F.col("researcherId").as("node"))
      )
      var frontier = visited
      val pairs    = List.newBuilder[Selected]
      val missing  = List.newBuilder[String]
      var reached  = 0
      var open     = true
      while reached < maxDepth && open do
        val next = Checkpointing.cut(
          frontier
            .withColumnRenamed("node", "src")
            .join(adj, Seq("src"))
            .select(F.col("dst").as("node"))
            .distinct()
            .join(visited, Seq("node"), "left_anti")
        )
        val m = next.agg(F.min("node")).first()
        if m.isNullAt(0) then open = false
        else
          reached += 1
          pairs += Selected(
            s"found-depth-$reached",
            s,
            m.getString(0),
            PartB.PathStatusFound,
            Some(reached)
          )
          visited = Checkpointing.cut(visited.union(next))
          frontier = next
      (reached + 1 to maxDepth).foreach(k => missing += s"found-depth-$k")

      val beyond = comps
        .where(F.col("componentId") === l1)
        .select(F.col("researcherId").as("node"))
        .join(visited, Seq("node"), "left_anti")
        .agg(F.min("node"))
        .first()
      if beyond.isNullAt(0) then missing += "beyond-depth-limit"
      else
        pairs += Selected(
          "beyond-depth-limit",
          s,
          beyond.getString(0),
          PartB.PathStatusBeyondDepth,
          None
        )

      ranked.lift(1) match
        case Some((c2, _)) =>
          pairs += Selected("disconnected-1", s, minIn(c2), PartB.PathStatusDisconnected, None)
        case None => missing += "disconnected-1"
      (ranked.lift(2), ranked.lift(3)) match
        case (Some((c3, _)), Some((c4, _))) =>
          pairs += Selected(
            "disconnected-2",
            minIn(c3),
            minIn(c4),
            PartB.PathStatusDisconnected,
            None
          )
        case _ => missing += "disconnected-2"

      negativeControl.foreach(n =>
        pairs += Selected("negative-control", n, s, PartB.PathStatusEndpointMissing, None)
      )
      val out = pairs.result()
      require(
        out.map(p => (p.sourceId, p.targetId)).distinct.size == out.size,
        s"duplicate pairs: $out"
      )
      Selection(out, missing.result(), researcherN, edgeN, componentN, ranked.map(_._2))
    finally
      val _ = comps.unpersist()

  private val ExpectRe = """^# expect (\d+) (\S+) depth=(\d+|-) (\S+)$""".r

  /** The `# expect <n> <status> depth=<d|-> <label>` header lines of a rendered pairs file. */
  def parseExpectations(text: String): List[(Int, String, Option[Int], String)] =
    text.linesIterator
      .map(_.trim)
      .collect { case ExpectRe(n, st, d, l) => (n.toInt, st, d.toIntOption, l) }
      .toList

  /** The versioned pairs file: provenance and rule header, expectations, then the pair lines. */
  def render(
      sel: Selection,
      fileName: String,
      partARunId: String,
      window: String,
      dataset: String,
      maxDepth: Int
  ): String =
    val head = List(
      s"# $fileName: ScholarChain real-data benchmark path pairs (Phase 16). Owner: spark-engineer.",
      "# Shipped as SCHOLARCHAIN_SPARK_PATH_PAIRS_URI; read by PartBMain --path-pairs through",
      "# PartB.parsePathPairs: one \"sourceResearcherId,targetResearcherId\" per line, '#' comments.",
      "#",
      s"# Source: Spark Part A run $partARunId, window $window,",
      s"# dataset $dataset. Selected from its window=$window/components and coauthor-edges tables:",
      s"# ${sel.researchers} researchers, ${sel.edges} edges, ${sel.components} components; the four",
      s"# largest components have sizes ${sel.rankedComponentSizes.mkString(", ")}.",
      s"# Generated by PathPairSelectionMain, rule $RuleVersion, maxPathDepth $maxDepth (equal to",
      "# SPARK_MAX_PATH_DEPTH in scripts/run-bounded-pipeline.sh). No randomness and no seed:",
      "#   L1..L4 = components by size descending, then componentId ascending;",
      "#   S = smallest researcherId (String order) of L1;",
      "#   found-depth-d: (S, smallest researcherId at BFS distance exactly d), d = 1..maxPathDepth;",
      "#   beyond-depth-limit: (S, smallest researcherId of L1 not within maxPathDepth hops);",
      "#   disconnected-1: (S, smallest of L2); disconnected-2: (smallest of L3, smallest of L4);",
      "#   negative-control: (N, S), N a researcher ID absent from the window (here the Zoe Ibanez",
      "#   sample endpoint of bounded-dev-path-pairs.txt).",
      s"# Categories the graph could not supply: ${
          if sel.unavailable.isEmpty then "none" else sel.unavailable.mkString(", ")
        }.",
      "#",
      "# Expected Part B status per pair, in line order (pinned by PathPairSelectionSuite):"
    )
    val expects = sel.pairs.zipWithIndex.map((p, i) =>
      s"# expect ${i + 1} ${p.expectedStatus} depth=${p.expectedDepth.fold("-")(_.toString)} ${p.label}"
    )
    val lines = sel.pairs.map(p => s"${p.sourceId},${p.targetId}")
    (head ++ expects ++ lines).mkString("", "\n", "\n")

/**
 * `PathPairSelectionMain --config <file> --part-a <run dir> --max-depth <n> --dataset <snapshot>
 * --out <local file> [--negative-control <researcherId>] [--file-name <name>] [--master <url>]
 * [--shuffle-partitions <n>]`. The window comes from the configuration (as in PartBMain). It reads
 * `<run dir>/manifest.json` and `<run dir>/window=<s>-<e>/{components,coauthor-edges}` and writes
 * the rendered pairs file to `--out`, which must not exist. Exits 2 on bad arguments.
 */
object PathPairSelectionMain:
  def main(args: Array[String]): Unit =
    val kv =
      if args.length % 2 != 0 then Map.empty[String, String]
      else args.grouped(2).map(a => a(0).stripPrefix("--") -> a(1)).toMap
    val missing =
      List("config", "part-a", "max-depth", "dataset", "out").filterNot(k =>
        kv.get(k).exists(_.trim.nonEmpty)
      )
    if missing.nonEmpty then
      System.err.println(s"missing arguments: ${missing.mkString(", ")}")
      sys.exit(2)
    val cfg = ConfigLoader.load(Some(Paths.get(kv("config"))), sys.env) match
      case Right(v) => v
      case Left(es) =>
        System.err.println(es.mkString("configuration errors:\n  ", "\n  ", ""))
        sys.exit(2)
    val ws       = s"${cfg.graph.window.startYear}-${cfg.graph.window.endYear}"
    val maxDepth = kv("max-depth").toInt
    val b0       = SparkSession
      .builder()
      .appName("scholarchain-spark-path-pair-selection")
      .config("spark.sql.shuffle.partitions", kv.getOrElse("shuffle-partitions", "4"))
    val spark   = kv.get("master").fold(b0)(m => b0.master(m)).getOrCreate()
    val metrics = new StageMetrics
    spark.sparkContext.addSparkListener(metrics)
    try
      val partA    = kv("part-a").stripSuffix("/")
      val manifest = ujson.read(JobFiles.readText(spark, s"$partA/manifest.json"))
      require(
        manifest("pipelineName").str == PartA.PipelineName,
        s"not a Part A run: ${manifest("pipelineName")}"
      )
      val runId = manifest("runId").str
      val sel   = PathPairSelection.select(
        spark.read.parquet(s"$partA/window=$ws/components"),
        spark.read.parquet(s"$partA/window=$ws/coauthor-edges"),
        maxDepth,
        kv.get("negative-control")
      )
      val out  = Paths.get(kv("out"))
      val text = PathPairSelection.render(
        sel,
        kv.getOrElse("file-name", out.getFileName.toString),
        runId,
        ws,
        kv("dataset"),
        maxDepth
      )
      val _ = Files.write(out, text.getBytes(UTF_8), StandardOpenOption.CREATE_NEW)
      println(
        s"PAIR-SELECT partA=$runId window=$ws rule=${PathPairSelection.RuleVersion} " +
          s"maxDepth=$maxDepth researchers=${sel.researchers} edges=${sel.edges} " +
          s"components=${sel.components} top4=${sel.rankedComponentSizes.mkString("/")}"
      )
      sel.pairs.foreach(p =>
        println(
          s"PAIR-SELECT pair ${p.label} ${p.expectedStatus} depth=${p.expectedDepth.fold("-")(_.toString)}"
        )
      )
      println(s"PAIR-SELECT unavailable=${sel.unavailable.mkString(",")}")
      metrics.snapshot.foreach((k, v) => println(s"PAIR-SELECT stage $k=$v"))
      println(s"PAIR-SELECT wrote $out (${sel.pairs.size} pairs)")
    finally spark.stop()
