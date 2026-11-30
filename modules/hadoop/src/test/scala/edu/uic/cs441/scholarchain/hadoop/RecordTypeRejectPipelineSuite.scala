package edu.uic.cs441.scholarchain.hadoop

import java.nio.charset.StandardCharsets
import java.nio.file.{Files, Path as JPath}
import org.apache.hadoop.conf.Configuration
import scala.jdk.CollectionConverters.*

/**
 * HADOOP-08 (autograder V2): no top-level DBLP element is dropped silently by Job 1. A `person`
 * record (declared by dblp.dtd, out of scope for the pipeline) and elements the DTD does not
 * declare (`frobnicate`, self-closing `widget`) sit between two normal articles. Job 1 runs in
 * LocalJobRunner; each out-of-scope or unknown element is counted and written to `rejects/v2` with
 * its reason, key, and provenance, and the articles' outputs equal those of a file without them.
 */
class RecordTypeRejectPipelineSuite extends munit.FunSuite:
  override val munitTimeout = scala.concurrent.duration.Duration(300, "s")
  import RecordTypeRejectPipelineSuite.*

  private def lines(dir: JPath, sub: String): Vector[String] =
    val d = dir.resolve(sub)
    if !Files.exists(d) then Vector.empty
    else
      Files.walk(d).iterator.asScala.toVector
        .filter(p => Files.isRegularFile(p) && p.getFileName.toString.startsWith("part"))
        .sortBy(_.toString)
        .flatMap(p => Files.readAllLines(p).asScala)

  /** Main-output part files directly under the job directory (not the named outputs). */
  private def mainLines(dir: JPath): Vector[String] =
    Files.list(dir).iterator.asScala.toVector
      .filter(p => Files.isRegularFile(p) && p.getFileName.toString.startsWith("part-r-"))
      .sortBy(_.toString)
      .flatMap(p => Files.readAllLines(p).asScala)

  private def hpath(p: JPath): String =
    val s = p.toAbsolutePath.toString.replace(java.io.File.separatorChar, '/')
    if s.startsWith("/") then "file://" + s else "file:///" + s

  private def conf(): Configuration =
    val c = new Configuration()
    c.set("mapreduce.framework.name", "local")
    c.set("fs.defaultFS", "file:///")
    c

  private def delete(d: JPath): Unit =
    if Files.exists(d) then
      Files.walk(d).iterator.asScala.toVector.sortBy(-_.getNameCount).foreach(Files.deleteIfExists)

  test("person and unknown top-level elements are counted and rejected; articles are unchanged") {
    LocalPipelineSuite.windowsPrerequisiteProblem(
      System.getProperty("os.name"),
      sys.env.get("HADOOP_HOME")
    ).foreach(msg => fail(msg))
    val in   = Files.createTempDirectory("sc-hadoop08-in")
    val outA = Files.createTempDirectory("sc-hadoop08-a")
    val outB = Files.createTempDirectory("sc-hadoop08-b")
    try
      val mixedFile = in.resolve("mixed").resolve("dblp-types.xml")
      val cleanFile = in.resolve("clean").resolve("dblp-types.xml")
      Files.createDirectories(mixedFile.getParent); Files.createDirectories(cleanFile.getParent)
      Files.write(mixedFile, Mixed.getBytes(StandardCharsets.ISO_8859_1))
      Files.write(cleanFile, Clean.getBytes(StandardCharsets.ISO_8859_1))
      val dtd = hpath(Fixtures.dblpDir.resolve("dblp.dtd"))
      val run = (file: JPath, base: JPath) =>
        val r1 =
          Pipeline.runExtract(conf(), hpath(file), dtd, hpath(base), Fixtures.runId, "types", 2)
        val r2 = Pipeline.runTeams(conf(), r1.output, hpath(base), Fixtures.runId, "types", 2, 50)
        (r1, r2)
      val (a1, a2) = run(mixedFile, outA)
      val (b1, b2) = run(cleanFile, outB)
      assert(a1.ok && a2.ok && b1.ok && b2.ok)
      val c = a1.counters
      println(s"HADOOP-08 counters mixed=$c clean=${b1.counters}")
      println(s"HADOOP-08 framework mixed=${a1.framework}")
      // 2 articles + person + frobnicate + widget.
      assertEquals(c("INPUT"), 5L)
      assertEquals(c("ACCEPTED"), 2L)
      assertEquals(c("REJECTED"), 3L)
      assertEquals(c("INPUT"), c("ACCEPTED") + c("REJECTED"))
      assertEquals(c("UNSUPPORTED_TYPE"), 1L)           // person
      assertEquals(c.getOrElse("UNKNOWN_TYPE", 0L), 2L) // frobnicate, widget
      assertEquals(c("SCHEMA_FAILURE"), 0L)
      assertEquals(
        a1.framework.get("ScholarChainUnsupportedRecordType:person"),
        Some(1L),
        a1.framework.toString
      )
      val outDir  = JPath.of(a1.output.toUri)
      val rejects = lines(outDir, "rejects/v2").map(upickle.default.read[RejectRecord](_))
      assertEquals(
        rejects.sortBy(_.inputOffset).map(r =>
          (r.reason, r.sourceRecordId, r.inputOffset, r.detail)
        ),
        Vector(
          (
            "unsupported-record-type",
            Some("homepages/99/990003"),
            Mixed.indexOf("<person ").toLong,
            "person"
          ),
          (
            "unknown-record-type",
            Some("tst/unknown/1"),
            Mixed.indexOf("<frobnicate ").toLong,
            "frobnicate"
          ),
          (
            "unknown-record-type",
            Some("tst/unknown/2"),
            Mixed.indexOf("<widget ").toLong,
            "widget"
          )
        )
      )
      for r <- rejects do
        assertEquals(r.rejectSchemaVersion, 2)
        assertEquals(r.sourceDataset, "dblp")
        assertEquals(r.snapshotId, "types")
        assertEquals(r.pipelineRunId, Fixtures.runId)
        assertEquals(r.inputFile, "dblp-types.xml")
      // The two articles' outputs are byte-identical to the run without the extra elements.
      val bDir = JPath.of(b1.output.toUri)
      assertEquals(b1.counters("INPUT"), 2L)
      assertEquals(lines(bDir, "rejects").size, 0)
      assertEquals(mainLines(outDir).sorted, mainLines(bDir).sorted)
      assertEquals(mainLines(outDir).size, 2)
      assertEquals(lines(outDir, "works").sorted, lines(bDir, "works").sorted)
      assertEquals(lines(outDir, "mentions").sorted, lines(bDir, "mentions").sorted)
      val (a2Dir, b2Dir) = (JPath.of(a2.output.toUri), JPath.of(b2.output.toUri))
      assertEquals(lines(a2Dir, "pairs").sorted, lines(b2Dir, "pairs").sorted)
      assertEquals(lines(a2Dir, "teams").sorted, lines(b2Dir, "teams").sorted)
      println(s"HADOOP-08 outputs mixed=$outDir clean=$bDir")
    finally Seq(in, outA, outB).foreach(delete)
  }

object RecordTypeRejectPipelineSuite:
  private val Header =
    """<?xml version="1.0" encoding="ISO-8859-1"?>
      |<!DOCTYPE dblp SYSTEM "dblp.dtd">
      |<dblp>
      |""".stripMargin

  val Article1: String =
    """<article key="journals/tst/Normal1" mdate="2024-01-01">
      |<author>Ada Sample 0001</author>
      |<author>Bob Sample 0002</author>
      |<author>J&uuml;rgen Sample 0003</author>
      |<title>A Normal Record.</title>
      |<year>2024</year>
      |<journal>J. Sample Data</journal>
      |</article>
      |""".stripMargin

  val Article2: String =
    """<inproceedings key="conf/tst/Normal2" mdate="2024-01-02">
      |<author>Ada Sample 0001</author>
      |<author>Cy Sample 0004</author>
      |<title>Another Normal Record.</title>
      |<year>2023</year>
      |<booktitle>TST</booktitle>
      |</inproceedings>
      |""".stripMargin

  /** Declared by dblp.dtd (`<!ELEMENT person ...>`), out of the pipeline's scope. */
  val Person: String =
    """<person key="homepages/99/990003" mdate="2024-01-01">
      |<author>Ada Sample 0001</author>
      |<note>person record</note>
      |</person>
      |""".stripMargin

  /** Not declared by dblp.dtd. */
  val Unknown: String =
    """<frobnicate key="tst/unknown/1" mdate="2024-01-01"><title>Not a DBLP type</title></frobnicate>
      |<widget key="tst/unknown/2" note="a > b"/>
      |""".stripMargin

  val Mixed: String = Header + Article1 + Person + Unknown + Article2 + "</dblp>\n"
  val Clean: String = Header + Article1 + Article2 + "</dblp>\n"
