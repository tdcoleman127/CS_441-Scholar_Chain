package edu.uic.cs441.scholarchain.spark

import edu.uic.cs441.scholarchain.core.ids.{IdFormat, IdKind}
import org.apache.spark.sql.{DataFrame, Row, SparkSession}
import org.apache.spark.sql.types.{StringType, StructField, StructType}

import java.nio.charset.StandardCharsets.UTF_8
import java.nio.file.{Files, Path, Paths}
import scala.jdk.CollectionConverters.*

/**
 * Phase 16: `PathPairSelection` (rule `path-pair-selection-v1`) on hand-checkable graphs, a
 * cross-check of its expectations against Part B's own `BoundedBfs`, and the pinned real-data pairs
 * file `modules/spark/conf/real-10k-path-pairs-v1.txt`.
 *
 * Known graph G (components by size: K1 8, K2 4, K3 3, K4d 1, K4e 1):
 *   - K1: path a0-a1-a2-a3-a4-a5-a6 plus a15 on a1. S = a0. Level 2 is {a15, a2}, and "a15" < "a2"
 *     in String order. Within 4 hops: a0, a1, a15, a2, a3, a4; beyond: a5, a6.
 *   - K2: star b0 (centre) with b1, b2, b3. K3: clique c0, c1, c2. K4d: d0 and K4e: e0, isolated;
 *     the size tie goes to the smaller componentId, K4d.
 */
class PathPairSelectionSuite extends munit.FunSuite:
  override val munitTimeout = scala.concurrent.duration.Duration(900, "s")

  private lazy val spark: SparkSession =
    val s = SparkSession
      .builder()
      .master("local[2]")
      .appName("scholarchain-spark-path-pair-selection-test")
      .config("spark.ui.enabled", "false")
      .config("spark.driver.host", "127.0.0.1")
      .config("spark.sql.shuffle.partitions", "4")
      .getOrCreate()
    s.sparkContext.setCheckpointDir(Files.createTempDirectory("sc-spark-ckpt").toUri.toString)
    s

  override def afterAll(): Unit = spark.stop()

  private val schemaC =
    StructType(Seq(StructField("researcherId", StringType), StructField("componentId", StringType)))
  private val schemaE =
    StructType(Seq(
      StructField("researcherLow", StringType),
      StructField("researcherHigh", StringType)
    ))
  private def cdf(cs: Seq[(String, String)]): DataFrame =
    spark.createDataFrame(cs.map((r, c) => Row(r, c)).asJava, schemaC)
  private def edf(es: Seq[(String, String)]): DataFrame =
    spark.createDataFrame(
      es.map((a, b) => if a < b then Row(a, b) else Row(b, a)).asJava,
      schemaE
    )

  private val k1    = Seq("a0", "a1", "a2", "a3", "a4", "a5", "a6", "a15")
  private val gComp =
    k1.map(_ -> "K1") ++ Seq("b0", "b1", "b2", "b3").map(_ -> "K2") ++
      Seq("c0", "c1", "c2").map(_ -> "K3") ++ Seq("d0" -> "K4d", "e0" -> "K4e")
  private val gEdges = (0 until 6).map(i => s"a$i" -> s"a${i + 1}") ++ Seq("a1" -> "a15") ++
    Seq("b0" -> "b1", "b0" -> "b2", "b0" -> "b3") ++
    Seq("c0" -> "c1", "c0" -> "c2", "c1" -> "c2")

  private def view(sel: PathPairSelection.Selection) =
    sel.pairs.map(p => (p.label, p.sourceId, p.targetId, p.expectedStatus, p.expectedDepth))

  test("known graph G, maxDepth 4: every category, smallest-ID choices, size-tie order") {
    val sel = PathPairSelection.select(cdf(gComp), edf(gEdges), 4, Some("zz-missing"))
    assertEquals(
      view(sel),
      List(
        ("found-depth-1", "a0", "a1", "found", Some(1)),
        ("found-depth-2", "a0", "a15", "found", Some(2)),
        ("found-depth-3", "a0", "a3", "found", Some(3)),
        ("found-depth-4", "a0", "a4", "found", Some(4)),
        ("beyond-depth-limit", "a0", "a5", "beyond-depth-limit", None),
        ("disconnected-1", "a0", "b0", "disconnected", None),
        ("disconnected-2", "c0", "d0", "disconnected", None),
        ("negative-control", "zz-missing", "a0", "endpoint-missing", None)
      )
    )
    assertEquals(sel.unavailable, Nil)
    assertEquals((sel.researchers, sel.edges, sel.components), (17L, 13L, 5L))
    assertEquals(sel.rankedComponentSizes, List(8L, 4L, 3L, 1L))
  }

  test("known graph G: Part B's BoundedBfs agrees with every expected depth and status") {
    val sel     = PathPairSelection.select(cdf(gComp), edf(gEdges), 4, Some("zz-missing"))
    val ps      = StructType(Seq("pairId", "sourceId", "targetId").map(StructField(_, StringType)))
    val members = gComp.map(_._1).toSet
    val valid   = sel.pairs.filter(p => members(p.sourceId) && members(p.targetId))
    val r       = BoundedBfs.run(
      spark.createDataFrame(valid.map(p => Row(p.label, p.sourceId, p.targetId)).asJava, ps),
      edf(gEdges).select(
        org.apache.spark.sql.functions.col("researcherLow").as("src"),
        org.apache.spark.sql.functions.col("researcherHigh").as("dst")
      ),
      4
    )
    val depth = r.paths.collect().map(x => x.getString(0) -> x.getInt(1)).toMap
    val comp  = gComp.toMap
    sel.pairs.foreach { p =>
      // Part B's status rule (PartB.scala, job 5), evaluated on the BFS result.
      val status =
        if !members(p.sourceId) || !members(p.targetId) then PartB.PathStatusEndpointMissing
        else if depth.contains(p.label) then PartB.PathStatusFound
        else if comp(p.sourceId) != comp(p.targetId) then PartB.PathStatusDisconnected
        else PartB.PathStatusBeyondDepth
      assertEquals(status, p.expectedStatus, p.label)
      assertEquals(depth.get(p.label), p.expectedDepth, p.label)
    }
  }

  test("maxDepth comes from the caller: maxDepth 1 on G moves the beyond pair to a15") {
    val sel = PathPairSelection.select(cdf(gComp), edf(gEdges), 1, None)
    assertEquals(
      view(sel).take(2),
      List(
        ("found-depth-1", "a0", "a1", "found", Some(1)),
        ("beyond-depth-limit", "a0", "a15", "beyond-depth-limit", None)
      )
    )
    assertEquals(sel.pairs.size, 4)
    intercept[IllegalArgumentException](
      PathPairSelection.select(cdf(gComp), edf(gEdges), 0, None)
    )
  }

  test("bridge graph (two triangles, one bridge): unavailable categories are listed, not forced") {
    val comp  = Seq("x0", "x1", "x2", "y0", "y1", "y2").map(_ -> "B")
    val edges = Seq(
      "x0" -> "x1",
      "x0" -> "x2",
      "x1" -> "x2",
      "x2" -> "y0",
      "y0" -> "y1",
      "y0" -> "y2",
      "y1" -> "y2"
    )
    val sel = PathPairSelection.select(cdf(comp), edf(edges), 4, None)
    assertEquals(
      view(sel),
      List(
        ("found-depth-1", "x0", "x1", "found", Some(1)),
        ("found-depth-2", "x0", "y0", "found", Some(2)),
        ("found-depth-3", "x0", "y1", "found", Some(3))
      )
    )
    assertEquals(
      sel.unavailable,
      List("found-depth-4", "beyond-depth-limit", "disconnected-1", "disconnected-2")
    )
  }

  test("star from a leaf, and a clique: depths 1 and 2 only, then 1 only") {
    val star = Seq("s9", "s1", "s2", "s3").map(_ -> "S")
    val sSel =
      PathPairSelection.select(
        cdf(star),
        edf(Seq("s9" -> "s1", "s9" -> "s2", "s9" -> "s3")),
        4,
        None
      )
    assertEquals(
      sSel.pairs.map(p => (p.targetId, p.expectedDepth)),
      List("s9" -> Some(1), "s2" -> Some(2))
    )
    val clique = Seq("k0", "k1", "k2", "k3")
    val cEdges = for a <- clique; b <- clique if a < b yield a -> b
    val cSel   = PathPairSelection.select(cdf(clique.map(_ -> "Q")), edf(cEdges), 4, None)
    assertEquals(cSel.pairs.map(p => (p.targetId, p.expectedDepth)), List("k1" -> Some(1)))
  }

  test("disconnected graph of isolates: no found pairs, both disconnected pairs") {
    val comp = Seq("i1" -> "C1", "i2" -> "C2", "i3" -> "C3", "i4" -> "C4")
    val sel  = PathPairSelection.select(cdf(comp), edf(Nil), 4, None)
    assertEquals(
      view(sel),
      List(
        ("disconnected-1", "i1", "i2", "disconnected", None),
        ("disconnected-2", "i3", "i4", "disconnected", None)
      )
    )
    assertEquals(
      sel.unavailable.take(5),
      (1 to 4).map(d => s"found-depth-$d").toList :+ "beyond-depth-limit"
    )
  }

  test("empty graph and a negative control that is a researcher both fail closed") {
    intercept[IllegalArgumentException](PathPairSelection.select(cdf(Nil), edf(Nil), 4, None))
    intercept[IllegalArgumentException](
      PathPairSelection.select(cdf(gComp), edf(gEdges), 4, Some("b2"))
    )
  }

  test("render: the pair lines parse back through PartB.parsePathPairs, expectations in order") {
    val sel  = PathPairSelection.select(cdf(gComp), edf(gEdges), 4, Some("zz-missing"))
    val text =
      PathPairSelection.render(sel, "g.txt", "run:v1:" + "e" * 64, "2015-2025", "fixture", 4)
    assertEquals(PartB.parsePathPairs(text), sel.pairs.map(p => p.sourceId -> p.targetId))
    assertEquals(
      PathPairSelection.parseExpectations(text),
      sel.pairs.zipWithIndex.map((p, i) => (i + 1, p.expectedStatus, p.expectedDepth, p.label))
    )
    assert(text.contains("run:v1:" + "e" * 64))
    assert(text.contains("Categories the graph could not supply: none."))
  }

  // ==== The committed real-data pairs file =========================================================
  //
  // The file is PathPairSelectionMain's output on the Part A tables of the run below, copied byte for
  // byte (agents may not run a main class, so the human ran it; Phase 16 step 1).

  private lazy val root: Path =
    Iterator
      .iterate(Paths.get("").toAbsolutePath)(_.getParent)
      .takeWhile(_ != null)
      .find(p => Files.exists(p.resolve("modules/spark/conf/bounded-dev.conf")))
      .getOrElse(fail("repository root with modules/spark/conf/bounded-dev.conf not found"))
  private def read(rel: String): String = new String(Files.readAllBytes(root.resolve(rel)), UTF_8)

  private val PartARunId =
    "run:v1:85b2b088c3a7fa40c10582b4a62a8256055640768054ef24fbab5b00a8b547aa"

  test(
    "real-10k-path-pairs-v1.txt: exact format, 8 pairs, expected categories, provenance"
  ) {
    val text  = read("modules/spark/conf/real-10k-path-pairs-v1.txt")
    val pairs = PartB.parsePathPairs(text)
    // No data line is silently dropped by the parser: every non-comment line is a pair.
    val dataLines = text.linesIterator.map(_.trim).filter(l => l.nonEmpty && !l.startsWith("#"))
    assertEquals(dataLines.size, 8)
    assertEquals(pairs.size, 8)
    assertEquals(pairs.distinct.size, 8)
    pairs.foreach { (a, b) =>
      assert(a != b, s"self pair $a")
      assert(IdFormat.isValid(IdKind.Researcher, a), a)
      assert(IdFormat.isValid(IdKind.Researcher, b), b)
    }
    val exp = PathPairSelection.parseExpectations(text)
    assertEquals(
      exp.map(e => (e._1, e._2, e._3, e._4)),
      List(
        (1, "found", Some(1), "found-depth-1"),
        (2, "found", Some(2), "found-depth-2"),
        (3, "found", Some(3), "found-depth-3"),
        (4, "found", Some(4), "found-depth-4"),
        (5, "beyond-depth-limit", None, "beyond-depth-limit"),
        (6, "disconnected", None, "disconnected-1"),
        (7, "disconnected", None, "disconnected-2"),
        (8, "endpoint-missing", None, "negative-control")
      )
    )
    // Rule shape: one source S for pairs 1-6; pair 7 avoids S; the negative control targets S.
    val s = pairs.head._1
    assertEquals(pairs.take(6).map(_._1).distinct, List(s))
    assert(pairs(6)._1 != s && pairs(6)._2 != s)
    assertEquals(pairs(7)._2, s)
    // The negative control is the Zoe Ibanez sample endpoint (first source of the Phase 15 file).
    assertEquals(
      pairs(7)._1,
      PartB.parsePathPairs(read("modules/spark/conf/bounded-dev-path-pairs.txt")).head._1
    )
    // Provenance and parameters recorded in the header.
    List(
      PartARunId,
      "window 2015-2025",
      "dataset dblp-2026-10-03-tcs-v1",
      "23150 researchers, 36594 edges, 5209 components",
      s"rule ${PathPairSelection.RuleVersion}, maxPathDepth 4",
      "Categories the graph could not supply: none."
    ).foreach(h => assert(text.contains(h), h))
    // 64-hex IDs may contain digit runs; no other 12-digit number (an account ID) may appear.
    val noIds = """[0-9a-f]{64}""".r.replaceAllIn(text, "")
    assert("""\d{12}""".r.findFirstIn(noIds).isEmpty, "12-digit number")
    assert(!text.contains("s3://"), "bucket URI")
  }

  test(
    "real-10k-path-pairs-v1.txt: maxPathDepth equals SPARK_MAX_PATH_DEPTH of the pipeline"
  ) {
    val script = read("scripts/run-bounded-pipeline.sh")
    val depth  = """(?m)^readonly SPARK_MAX_PATH_DEPTH=(\d+)$""".r
      .findFirstMatchIn(script)
      .map(_.group(1).toInt)
      .getOrElse(fail("SPARK_MAX_PATH_DEPTH not found"))
    val exp =
      PathPairSelection.parseExpectations(read("modules/spark/conf/real-10k-path-pairs-v1.txt"))
    assertEquals(exp.flatMap(_._3).max, depth)
    assertEquals(exp.count(_._2 == PartB.PathStatusFound), depth)
  }
