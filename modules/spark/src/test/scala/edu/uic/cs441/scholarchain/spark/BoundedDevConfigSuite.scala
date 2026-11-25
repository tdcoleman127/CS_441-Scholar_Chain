package edu.uic.cs441.scholarchain.spark

import edu.uic.cs441.scholarchain.core.config.{ConfigError, ConfigLoader}
import edu.uic.cs441.scholarchain.core.ids.{IdFormat, IdKind, StableIds}
import edu.uic.cs441.scholarchain.core.json.Wire
import edu.uic.cs441.scholarchain.core.model.*
import edu.uic.cs441.scholarchain.er.{
  Features,
  MatchPath,
  Outputs,
  ResolutionRecord,
  ResolutionStatus,
  Resolver
}
import org.apache.spark.sql.SparkSession

import java.nio.charset.StandardCharsets
import java.nio.file.{Files, Path, Paths}

/**
 * Phase 15: the committed bounded-dev Spark inputs, `modules/spark/conf/bounded-dev.conf`
 * (SCHOLARCHAIN_SPARK_CONFIG_URI) and `modules/spark/conf/bounded-dev-path-pairs.txt`
 * (SCHOLARCHAIN_SPARK_PATH_PAIRS_URI), checked through the real loaders (core `ConfigLoader`,
 * `PartB.parsePathPairs`) and through local Part A plus Part B runs: on PartASuite's fixture (every
 * sample-derived pair is endpoint-missing) and on Hadoop-shaped inputs built from the committed
 * DBLP sample, with and without an ER merge (window 2015-2025: pairs 1 and 2 found at depth 1, pair
 * 3 disconnected, pair 4 disconnected without the merge and found at depth 2 with it).
 *
 * Path-pair endpoints are derived from the committed DBLP sample with the stable ID functions the
 * pipeline uses: Hadoop's mention ID (`StableIds.mentionId(work:dblp:<key>, position, dblp, key)`)
 * and Part A's researcher ID (`IdUdfs.researcherId("dblp", anchor)`, anchor = the smallest mention
 * ID of the identity cluster). Each endpoint is the smallest mention ID among that person's own
 * mentions, so it names a researcher whether or not ER merges that person's mentions; only an ER
 * merge with a different person whose mention ID is smaller would retire it (Part B then reports
 * the pair as endpoint-missing).
 */
class BoundedDevConfigSuite extends munit.FunSuite:
  override val munitTimeout = scala.concurrent.duration.Duration(900, "s")

  private val root: Path =
    Iterator
      .iterate(Paths.get("").toAbsolutePath)(_.getParent)
      .takeWhile(_ != null)
      .find(p => Files.exists(p.resolve("modules/spark/conf/bounded-dev.conf")))
      .getOrElse(fail("repository root with modules/spark/conf/bounded-dev.conf not found"))
  private val confPath  = root.resolve("modules/spark/conf/bounded-dev.conf")
  private val pairsPath = root.resolve("modules/spark/conf/bounded-dev-path-pairs.txt")
  private val dblpPath  = root.resolve("datasets/samples/dblp/dblp-sample.xml")

  private def read(p: Path): String = new String(Files.readAllBytes(p), StandardCharsets.UTF_8)

  private def mention(key: String, pos: Int): String =
    val w = StableIds.workId(IdNamespace.Dblp, key).fold(e => fail(e.toString), identity)
    StableIds.mentionId(w, pos, SourceType.Dblp, key)

  /** A sample person: the raw DBLP author text and every (record key, author position). */
  final private case class Person(raw: String, at: List[(String, Int)]):
    def researcherId: String = IdUdfs.researcherId("dblp", at.map(mention).min)

  private val ip23     = "journals/scsample/SampleIP23"
  private val p25      = "journals/scsample/SampleP25"
  private val zoe      = Person("Zo&euml; Ib&aacute;&ntilde;ez", List(ip23 -> 1))
  private val lucja    = Person("&#321;ucja Pr&oacute;bka", List(ip23 -> 2))
  private val soren    = Person("S&oslash;ren Pr&oslash;ve", List(p25 -> 1))
  private val nguyen   = Person("Nguy&#7877;n Th&#7883; M&#7851;u", List(p25 -> 2))
  private val carberry = Person(
    "Josiah Carberry",
    List("conf/scsample/CarberryMS24" -> 0, "journals/corr/abs-2401-99901" -> 0)
  )
  // Not an endpoint: the intermediary of pair 4 when ER merges her 2024 and 2025 mentions.
  private val ada = Person("Ada Sample 0001", List("conf/scsample/CarberryMS24" -> 2, p25 -> 0))
  private val expectedPairs: List[(Person, Person)] =
    List(zoe -> lucja, soren -> nguyen, zoe -> soren, soren -> carberry)

  private def expectedLines: String =
    expectedPairs.map((a, b) => s"${a.researcherId},${b.researcherId}").mkString("\n")

  /** A keyed DBLP publication record of the committed sample (article or inproceedings). */
  final private case class SampleWork(
      key: String,
      title: String,
      year: Option[Int],
      authors: Vector[String]
  ):
    def workId: String =
      StableIds.workId(IdNamespace.Dblp, key).fold(e => fail(e.toString), identity)

  private lazy val sampleWorks: List[SampleWork] =
    val xml      = new String(Files.readAllBytes(dblpPath), StandardCharsets.ISO_8859_1)
    val recordRe = """(?s)<(article|inproceedings)\s[^>]*key="([^"]+)"[^>]*>(.*?)</\1>""".r
    val authorRe = """<author[^>]*>([^<]*)</author>""".r
    val titleRe  = """(?s)<title>(.*?)</title>""".r
    val yearRe   = """<year>(\d{4})</year>""".r
    recordRe
      .findAllMatchIn(xml)
      .map { m =>
        val body = m.group(3)
        SampleWork(
          m.group(2),
          titleRe.findFirstMatchIn(body).fold("")(_.group(1)),
          yearRe.findFirstMatchIn(body).map(_.group(1).toInt),
          authorRe.findAllMatchIn(body).map(_.group(1)).toVector
        )
      }
      .toList

  private val hadoopRun = "run:v1:" + "c" * 64
  private val erRun     = "run:v1:" + "d" * 64

  private def esc(s: String): String = s.replace("\\", "\\\\").replace("\"", "\\\"")

  private def provJson(key: String): String =
    s"""{"sourceDataset":"dblp","sourceRecordId":"${esc(key)}","pipelineRunId":"$hadoopRun"}"""

  private def resolution(a: String, b: String, st: ResolutionStatus, policy: String) =
    val (lo, hi) = if a.compareTo(b) <= 0 then (a, b) else (b, a)
    val pairId   = s"mention|$lo|$hi"
    val outcome  =
      if st == ResolutionStatus.Accepted then MatchOutcome.Merge else MatchOutcome.NonMatch
    ResolutionRecord(
      Resolver.RecordSchemaVersion,
      s"erdecision:v1:$pairId",
      pairId,
      "mention",
      "bk",
      lo,
      hi,
      st,
      MatchPath.Probabilistic,
      outcome,
      MatchDecider.Model,
      Some(0.9),
      0.9,
      policy,
      Features.SpecVersion,
      None,
      Nil,
      Nil,
      Provenance(SourceType.ScholarChainPipeline, pairId, erRun),
      Provenance(SourceType.Dblp, "sample", hadoopRun),
      Provenance(SourceType.Dblp, "sample", hadoopRun),
      Some(0.9),
      Some(true)
    )

  /**
   * Hadoop-shaped Part A inputs built from the committed DBLP sample, with the same IDs Hadoop
   * derives (work:dblp:<key>; mention ID over work, position, dblp, key): every author mention,
   * every within-work mention pair in canonical order, and every work. ER: Josiah Carberry's two
   * mentions are accepted as one researcher; Ada Sample 0001's 2024 and 2025 mentions are accepted
   * when `mergeAda`, and rejected (a merge veto) otherwise.
   */
  private def sampleFixture(root: Path, mergeAda: Boolean, erPolicy: String): PartAInputs =
    def lines(p: Path, ls: Seq[String]): Unit =
      Files.createDirectories(p.getParent)
      Files.write(p, ls.mkString("", "\n", "\n").getBytes(StandardCharsets.UTF_8))
    def yearJson(w: SampleWork) = w.year.fold("null")(_.toString)
    val ap                      =
      for
        w           <- sampleWorks
        (name, pos) <- w.authors.zipWithIndex
      yield s"""{"mentionId":"${mention(w.key, pos)}","workId":"${w.workId}",""" +
        s""""authorPosition":$pos,"normalizedName":"${esc(name.toLowerCase)}",""" +
        s""""year":${yearJson(w)},"provenance":${provJson(w.key)}}"""
    lines(root.resolve("team-extract/authorpapers/part-r-00000"), ap)
    val pairs =
      for
        w <- sampleWorks
        i <- w.authors.indices
        j <- w.authors.indices if i < j
      yield
        val (mi, mj)             = (mention(w.key, i), mention(w.key, j))
        val ((lo, pl), (hi, ph)) = if mi < mj then ((mi, i), (mj, j)) else ((mj, j), (mi, i))
        s"""{"mentionLow":"$lo","mentionHigh":"$hi","positionLow":$pl,"positionHigh":$ph,""" +
          s""""nameLow":"n","nameHigh":"n","workId":"${w.workId}","year":${yearJson(w)},""" +
          s""""provenance":${provJson(w.key)}}"""
    lines(root.resolve("team-extract/pairs/part-r-00000"), pairs)
    val works = sampleWorks.map(w =>
      Wire.encode(
        WorkRecord(
          1,
          w.workId,
          w.title,
          w.year,
          None,
          Nil,
          Nil,
          Provenance(SourceType.Dblp, w.key, hadoopRun)
        )
      )
    )
    lines(root.resolve("dblp-extract/works/part-r-00000"), works)
    val carb  = carberry.at.map(mention)
    val ada24 = mention(ada.at(0)._1, ada.at(0)._2)
    val ada25 = mention(ada.at(1)._1, ada.at(1)._2)
    val adaSt = if mergeAda then ResolutionStatus.Accepted else ResolutionStatus.Rejected
    val er    = root.resolve("er")
    Outputs.writeRun(
      er,
      List(
        resolution(carb(0), carb(1), ResolutionStatus.Accepted, erPolicy),
        resolution(ada24, ada25, adaSt, erPolicy)
      ),
      10,
      erRun,
      erPolicy
    )
    def uri(p: Path): String =
      val s = p.toAbsolutePath.toString.replace(java.io.File.separatorChar, '/')
      if s.startsWith("/") then "file://" + s else "file:///" + s
    PartAInputs(
      uri(root.resolve("team-extract/authorpapers")),
      uri(root.resolve("team-extract/pairs")),
      uri(root.resolve("dblp-extract/works")),
      uri(er)
    )

  private val infraKeys: Set[String] = Set(
    "profile",
    "aws.region",
    "aws.account-id",
    "storage.raw-bucket",
    "storage.curated-bucket",
    "storage.vector-bucket",
    "storage.vector-index",
    "storage.dynamodb-table-prefix",
    "storage.neptune-endpoint",
    "storage.run-manifest-prefix",
    "models.embedding-model-id",
    "models.generation-model-id"
  )

  private def loadConf() =
    ConfigLoader.load(Some(confPath), Map.empty).fold(es => fail(es.mkString("; ")), identity)

  test("bounded-dev.conf loads through ConfigLoader with exactly the approved values") {
    val cfg = loadConf()
    assertEquals(cfg.configSchemaVersion, 1)
    assertEquals(cfg.entityResolution.policyVersion, "er-policy-v5")
    assertEquals(cfg.entityResolution.autoMatchThreshold, 0.85)
    assertEquals(cfg.entityResolution.reviewThreshold, 0.55)
    // Bounded EMR runs only (human decision, Phase 15); the runtime stays at 2015-2020.
    assertEquals(cfg.graph.window, YearWindow(2015, 2025))
    assertEquals(cfg.graph.policyVersion, "coauthor-policy-v1")
    assertEquals(cfg.bridges.algorithm, "label-propagation-v1-synthetic")
    assertEquals(cfg.bridges.maxIterations, 10)
    assertEquals(cfg.bridges.minEdgeWeight, 1.0)
  }

  test("bounded-dev.conf: no algorithm key is a placeholder; only infrastructure keys are") {
    val problems = loadConf().placeholderProblems
    val keys     = problems.map(_.takeWhile(_ != ' ')).toSet
    List("entity-resolution.", "graph.", "bridges.").foreach(prefix =>
      assert(!keys.exists(_.startsWith(prefix)), s"$prefix placeholder in $problems")
    )
    // The file holds no account, bucket, endpoint, or model setting on purpose, so these keep their
    // core-reference placeholders. Part A and Part B read only graph.* from the configuration.
    assertEquals(keys, infraKeys)
  }

  test("bounded-dev.conf holds no account ID, bucket URI, ARN, or endpoint") {
    val text = read(confPath)
    assert("""\d{12}""".r.findFirstIn(text).isEmpty, "12-digit number")
    List("s3://", "arn:", "amazonaws.com", "secret", "password").foreach(s =>
      assert(!text.toLowerCase.contains(s), s)
    )
  }

  test("without bounded-dev.conf the graph and algorithm keys fail closed") {
    val es   = ConfigLoader.load(None, Map.empty).swap.getOrElse(fail("loaded without the file"))
    val miss = es.collect { case ConfigError.Missing(p) => p }.toSet
    List(
      "entity-resolution.policy-version",
      "graph.window-start-year",
      "graph.window-end-year",
      "graph.policy-version",
      "bridges.algorithm"
    ).foreach(k => assert(miss(s"scholarchain.$k"), s"$k not reported missing: $es"))
  }

  test("the path-pairs file parses with PartB.parsePathPairs to the sample-derived pairs") {
    val parsed   = PartB.parsePathPairs(read(pairsPath))
    val expected = expectedPairs.map((a, b) => a.researcherId -> b.researcherId)
    assertEquals(parsed, expected, s"expected file lines:\n$expectedLines")
    assert(parsed.size >= 3 && parsed.size <= 5, s"${parsed.size} pairs")
    assertEquals(parsed.distinct.size, parsed.size)
    parsed.foreach { (a, b) =>
      assert(a != b, s"self pair $a")
      assert(IdFormat.isValid(IdKind.Researcher, a), a)
      assert(IdFormat.isValid(IdKind.Researcher, b), b)
    }
  }

  test("PartB.parsePathPairs: comments, blanks, whitespace, and malformed lines") {
    val text = "# c\n\n  r1 , r2  \nr3,r4,r5\nonlyone\n#r6,r7\nr8,r9\r\n"
    assertEquals(PartB.parsePathPairs(text), List("r1" -> "r2", "r8" -> "r9"))
    assertEquals(PartB.parsePathPairs(""), Nil)
  }

  test("pair endpoints are the named authors at the stated positions in the DBLP sample") {
    val xml = new String(Files.readAllBytes(dblpPath), StandardCharsets.ISO_8859_1)
    def record(key: String): String =
      val start = xml.indexOf(s"""key="$key"""")
      assert(start >= 0, s"record $key not in sample")
      xml.substring(start, xml.indexOf("</title>", start))
    val authorRe = """<author[^>]*>([^<]*)</author>""".r
    List(zoe, lucja, soren, nguyen, carberry, ada).foreach(p =>
      p.at.foreach { (key, pos) =>
        val authors = authorRe.findAllMatchIn(record(key)).map(_.group(1)).toVector
        assertEquals(authors.lift(pos), Some(p.raw), s"$key position $pos")
      }
    )
  }

  test("the committed DBLP sample has works inside the bounded-dev window") {
    val w      = loadConf().graph.window
    val inside = sampleWorks.filter(_.year.exists(y => y >= w.startYear && y <= w.endYear))
    assertEquals(
      inside.map(_.key).toSet,
      Set("conf/scsample/CarberryMS24", "journals/corr/abs-2401-99901", ip23, p25)
    )
    // Every committed path-pair endpoint has a mention on an in-window work.
    List(zoe, lucja, soren, nguyen, carberry).foreach(p =>
      assert(p.at.exists((k, _) => inside.exists(_.key == k)), p.raw)
    )
  }

  test("local Part A and Part B run on the Part A fixture with bounded-dev.conf and the pairs") {
    val cfg   = loadConf()
    val spark = SparkSession
      .builder()
      .master("local[2]")
      .appName("scholarchain-spark-bounded-dev-test")
      .config("spark.ui.enabled", "false")
      .config("spark.driver.host", "127.0.0.1")
      .config("spark.sql.shuffle.partitions", "4")
      .getOrCreate()
    val fx   = new PartASuite
    val tmp  = Files.createTempDirectory("sc-spark-bounded-dev")
    val outA = fx.uri(tmp.resolve("out-a"))
    // Iteration and partition counts are scripts/run-bounded-pipeline.sh's fixed smoke values.
    val a = PartA.run(
      spark,
      fx.fixture(tmp),
      PartAParams(cfg.graph.window, cfg.graph.policyVersion, 20, 4),
      cfg.fingerprint,
      "test",
      1,
      outA
    )
    assertEquals(a.failures, Nil)
    assert(JobFiles.exists(spark, s"${a.outputBase}/window=2015-2025"))
    val pairs = PartB.parsePathPairs(read(pairsPath))
    val p     = PartBParams(cfg.graph.window, cfg.graph.policyVersion, 10, 4, 20, 4, pairs)
    val b     =
      PartB.run(spark, a.outputBase, p, cfg.fingerprint, "test", 1, fx.uri(tmp.resolve("out-b")))
    assertEquals(b.failures, Nil, s"invariant failures: ${b.failures}")
    // Sample-derived endpoints are not researchers of the fixture: every pair is reported, none
    // fails the run.
    assertEquals(b.count("paths:endpoint-missing"), pairs.size.toLong)
    List("found", "beyond-depth-limit", "disconnected", "invalid-pair").foreach(s =>
      assertEquals(b.count(s"paths:$s"), 0L, s)
    )
    assertEquals(b.count("pathHops"), 0L)
    val params = ujson.read(JobFiles.readText(spark, s"${b.outputBase}/params.json"))
    assertEquals(params("windowStartYear").num.toInt, 2015)
    assertEquals(params("windowEndYear").num.toInt, 2025)
    assertEquals(params("policyVersion").str, "coauthor-policy-v1")
    assertEquals(params("coreConfigFingerprint").str, cfg.fingerprint)
    assertEquals(params("pathPairs").arr.size, pairs.size)
    val paths = spark.read.parquet(s"${b.outputBase}/export/paths/graphWindow=2015-2025")
    assertEquals(paths.count(), pairs.size.toLong)
    assertEquals(paths.where("status <> 'endpoint-missing'").count(), 0L)
  }

  test("local Part A and Part B on the committed DBLP sample: non-empty graph, expected paths") {
    val cfg   = loadConf()
    val spark = SparkSession
      .builder()
      .master("local[2]")
      .appName("scholarchain-spark-bounded-dev-sample-test")
      .config("spark.ui.enabled", "false")
      .config("spark.driver.host", "127.0.0.1")
      .config("spark.sql.shuffle.partitions", "4")
      .getOrCreate()
    val pairs                = PartB.parsePathPairs(read(pairsPath))
    val ws                   = s"${cfg.graph.window.startYear}-${cfg.graph.window.endYear}"
    def uri(p: Path): String =
      val s = p.toAbsolutePath.toString.replace(java.io.File.separatorChar, '/')
      if s.startsWith("/") then "file://" + s else "file:///" + s

    /** Part A then Part B; returns the coauthor edge count and pairId -> (status, depth, nodes). */
    def runBoth(mergeAda: Boolean): (Long, Map[(String, String), (String, Option[Int], Int)]) =
      val tmp = Files.createTempDirectory("sc-spark-bounded-dev-sample")
      val a   = PartA.run(
        spark,
        sampleFixture(tmp, mergeAda, cfg.entityResolution.policyVersion),
        PartAParams(cfg.graph.window, cfg.graph.policyVersion, 20, 4),
        cfg.fingerprint,
        "test",
        1,
        uri(tmp.resolve("out-a"))
      )
      assertEquals(a.failures, Nil, s"Part A invariant failures: ${a.failures}")
      val p = PartBParams(cfg.graph.window, cfg.graph.policyVersion, 10, 4, 20, 4, pairs)
      val b =
        PartB.run(spark, a.outputBase, p, cfg.fingerprint, "test", 1, uri(tmp.resolve("out-b")))
      assertEquals(b.failures, Nil, s"Part B invariant failures: ${b.failures}")
      assertEquals(b.invariantStatus, "pass")
      assert(b.count("communities") > 0L)
      val rows = spark.read
        .parquet(s"${b.outputBase}/export/paths/graphWindow=$ws")
        .collect()
        .map(r =>
          (r.getAs[String]("sourceId"), r.getAs[String]("targetId")) -> (
            r.getAs[String]("status"),
            Option(r.getAs[Any]("depth")).map(_.toString.toInt),
            r.getAs[scala.collection.Seq[String]]("nodeIds").size
          )
        )
        .toMap
      (a.count("coauthorEdges"), rows)

    val keyOf                                                             = pairs.toVector
    def st(i: Int, ps: Map[(String, String), (String, Option[Int], Int)]) = ps(keyOf(i))

    // Without the Ada Sample 0001 merge (ER rejects it): 6 edges from the two 2024 works (Carberry
    // merged), 3 from SampleIP23, C(24, 2) = 276 from SampleP25.
    val (edgesNo, no) = runBoth(mergeAda = false)
    assertEquals(edgesNo, 285L)
    assertEquals(st(0, no), ("found", Some(1), 2))
    assertEquals(st(1, no), ("found", Some(1), 2))
    assertEquals(st(2, no), ("disconnected", None, 0))
    assertEquals(st(3, no), ("disconnected", None, 0))

    // With the merge of Ada's CarberryMS24 and SampleP25 mentions (her CoRR mention stays its own
    // researcher), no edge pair coincides, so still 285 edges; Soren now reaches Carberry in two
    // hops through Ada Sample 0001.
    val (edgesYes, yes) = runBoth(mergeAda = true)
    assertEquals(edgesYes, 285L)
    assertEquals(st(0, yes), ("found", Some(1), 2))
    assertEquals(st(1, yes), ("found", Some(1), 2))
    assertEquals(st(2, yes), ("disconnected", None, 0))
    assertEquals(st(3, yes), ("found", Some(2), 3))
  }
