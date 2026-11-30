package edu.uic.cs441.scholarchain.hadoop

import java.io.ByteArrayInputStream
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import org.apache.hadoop.conf.Configuration
import org.apache.hadoop.fs.Path
import org.apache.hadoop.mapreduce.TaskAttemptID
import org.apache.hadoop.mapreduce.lib.input.FileSplit
import org.apache.hadoop.mapreduce.task.TaskAttemptContextImpl

/**
 * HADOOP-08 (autograder V2) unit tests, cluster-free: dblp.dtd declares `person` as a top-level
 * record type, and the scanner skipped it (and any undeclared element) without a counter or reject.
 * Now every DTD record type is scanned, undeclared top-level elements are emitted, and the parser
 * and the Job 1 counter mapping classify both. RecordTypeRejectPipelineSuite runs the same fixture
 * through Job 1 in LocalJobRunner.
 */
class RecordTypeRejectSuite extends munit.FunSuite:
  import Fixtures.*
  import RecordTypeRejectPipelineSuite.{Clean, Mixed}

  private val Root = Some(DblpRecordParser.RootElement)

  private def scan(xml: String, splitSize: Int, root: Option[String]): Vector[(Long, String)] =
    val bytes = xml.getBytes(StandardCharsets.ISO_8859_1)
    (0 until bytes.length by splitSize).toVector.flatMap { start =>
      val in = new ByteArrayInputStream(bytes); in.skip(start.toLong)
      val s  = new DblpRecordScanner(
        in,
        start.toLong,
        math.min(bytes.length, start + splitSize).toLong,
        DblpRecordParser.AllRecordTypes,
        root
      )
      Iterator.continually(s.next()).takeWhile(_.isDefined).flatten.toVector
    }

  private def whole(xml: String, root: Option[String] = Root) = scan(xml, Int.MaxValue / 2, root)

  private def reasons(xml: String): Vector[(String, Option[String], String)] =
    whole(xml).map((_, t) => DblpRecordParser.parse(t, entities, runId)).map {
      case Right(p)  => ("accepted", Some(p.work.provenance.sourceRecordId), p.recordType)
      case Left(rej) => (rej.reason, rej.sourceRecordId, rej.detail)
    }

  test("the scanner's record types are exactly the root children that dblp.dtd declares") {
    val decl = """<!ELEMENT\s+dblp\s*\(([^)]*)\)""".r
      .findFirstMatchIn(read("dblp.dtd"))
      .map(_.group(1))
      .getOrElse(fail("dblp.dtd has no <!ELEMENT dblp (...)> declaration"))
    val declared = decl.split('|').map(_.trim).filter(_.nonEmpty).toSet
    assert(declared("person"), declared)
    assertEquals(DblpRecordParser.AllRecordTypes, declared)
  }

  test("person and undeclared top-level elements are emitted, one per start tag, with offsets") {
    val recs = whole(Mixed)
    assertEquals(
      recs.map(_._1),
      Vector("<article ", "<person ", "<frobnicate ", "<widget ", "<inproceedings ")
        .map(t => Mixed.indexOf(t).toLong)
    )
    for (off, text) <- recs do
      assert(Mixed.substring(off.toInt).startsWith(text), s"offset $off")
    assert(recs(1)._2.endsWith("</person>"), recs(1)._2)
    assert(recs(2)._2.endsWith("</frobnicate>"), recs(2)._2)
    assertEquals(recs(3)._2, """<widget key="tst/unknown/2" note="a > b"/>""")
  }

  test("parser: person is unsupported-record-type, undeclared elements unknown-record-type") {
    assertEquals(
      reasons(Mixed),
      Vector(
        ("accepted", Some("journals/tst/Normal1"), "article"),
        ("unsupported-record-type", Some("homepages/99/990003"), "person"),
        ("unknown-record-type", Some("tst/unknown/1"), "frobnicate"),
        ("unknown-record-type", Some("tst/unknown/2"), "widget"),
        ("accepted", Some("conf/tst/Normal2"), "inproceedings")
      )
    )
    // www and data keep their reason (no change for the existing sample rejects).
    val www = """<www key="homepages/1/2"><author>A B</author><title>Home Page</title></www>"""
    assertEquals(
      DblpRecordParser.parse(www, entities, runId).left.map(_.reason),
      Left("unsupported-record-type")
    )
    val data = """<data key="data/x/1"><title>D</title></data>"""
    assertEquals(
      DblpRecordParser.parse(data, entities, runId).left.map(_.reason),
      Left("unsupported-record-type")
    )
  }

  test("every split size yields the same elements as one split (no loss, no duplicate)") {
    val tricky =
      """<?xml version="1.0" encoding="ISO-8859-1"?>
        |<!DOCTYPE dblp SYSTEM "dblp.dtd">
        |<dblp>
        |<lead key="tst/u/0">before any record</lead>
        |<article key="journals/tst/A"><author>A B</author><title>T</title><year>2020</year></article>
        |<foo key="tst/u/1"><bar>nested</bar></foo><baz key="tst/u/2"/>
        |<person key="homepages/1/1"><author>A B</author></person>
        |<foo key="tst/u/3"
        |<article key="journals/tst/B"><author>C D</author><title>U</title><year>2021</year></article>
        |</dblp>
        |<trailer key="tst/u/4">after the root</trailer>
        |""".stripMargin
    for xml <- Seq(Mixed, tricky) do
      val one = whole(xml)
      for size <- 1 to xml.length + 1 do assertEquals(scan(xml, size, Root), one, s"split=$size")
    val keys = whole(tricky).map((_, t) => DblpRecordParser.parse(t, entities, runId)).map {
      case Right(p)  => p.work.provenance.sourceRecordId  -> "accepted"
      case Left(rej) => rej.sourceRecordId.getOrElse("?") -> rej.reason
    }
    assertEquals(
      keys,
      Vector(
        "tst/u/0"        -> "unknown-record-type",
        "journals/tst/A" -> "accepted",
        "tst/u/1"        -> "unknown-record-type",
        "tst/u/2"        -> "unknown-record-type",
        "homepages/1/1"  -> "unsupported-record-type",
        "tst/u/3"        -> "xml-not-well-formed", // broken start tag: still its own reject
        "journals/tst/B" -> "accepted",
        "tst/u/4"        -> "unknown-record-type"
      )
    )
  }

  test("in-scope records are cut exactly as before: samples and the clean fixture are unchanged") {
    for xml <- Seq(read("dblp-sample.xml"), read("dblp-malformed.xml"), Clean) do
      val before = whole(xml, None)
      assertEquals(whole(xml), before)
      for size <- Seq(1, 7, 64, 100, 333, 1000, 4096) do
        assertEquals(scan(xml, size, Root), before, s"split=$size")
  }

  test(
    "Job 1 counters: each reject reason maps to one split counter; per-type only for DTD types"
  ) {
    val expected = Map(
      "missing-key"             -> ScCounter.MISSING_KEY,
      "unsupported-record-type" -> ScCounter.UNSUPPORTED_TYPE,
      "unknown-record-type"     -> ScCounter.UNKNOWN_TYPE,
      "undeclared-entity"       -> ScCounter.SCHEMA_FAILURE,
      "xml-not-well-formed"     -> ScCounter.SCHEMA_FAILURE,
      "truncated-record"        -> ScCounter.SCHEMA_FAILURE,
      "missing-title"           -> ScCounter.SCHEMA_FAILURE,
      "schema-failure"          -> ScCounter.SCHEMA_FAILURE
    )
    for (r, c) <- expected do assertEquals(DblpExtractMapper.counterFor(r), c, r)
    val person = Rejection("unsupported-record-type", Some("homepages/1/1"), "person")
    assertEquals(DblpExtractMapper.recordTypeCounter(person), Some("person"))
    val unknown = Rejection("unknown-record-type", Some("tst/u/1"), "frobnicate")
    assertEquals(DblpExtractMapper.recordTypeCounter(unknown), None)
    val forged = Rejection("unsupported-record-type", None, "not-a-dtd-type")
    assertEquals(DblpExtractMapper.recordTypeCounter(forged), None)
  }

  test("reject rows for person and unknown elements carry reason, key, and provenance") {
    val rows = whole(Mixed).flatMap { (off, t) =>
      DblpRecordParser.parse(t, entities, runId).left.toOption
        .map(DblpExtractMapper.rejectRecord(_, "dblp-types.xml", "types", runId, off))
    }
    assertEquals(
      rows.map(r => (r.reason, r.sourceRecordId, r.inputOffset)),
      Vector(
        ("unsupported-record-type", Some("homepages/99/990003"), Mixed.indexOf("<person ").toLong),
        ("unknown-record-type", Some("tst/unknown/1"), Mixed.indexOf("<frobnicate ").toLong),
        ("unknown-record-type", Some("tst/unknown/2"), Mixed.indexOf("<widget ").toLong)
      )
    )
    for r <- rows do
      assertEquals(
        (r.rejectSchemaVersion, r.sourceDataset, r.snapshotId, r.pipelineRunId, r.inputFile),
        (2, "dblp", "types", runId, "dblp-types.xml")
      )
  }

  test("DblpXmlRecordReader passes the root, so it emits unknown elements for any split") {
    val dir  = Files.createTempDirectory("sc-hadoop08-rr")
    val file = dir.resolve("dblp-types.xml")
    try
      Files.write(file, Mixed.getBytes(StandardCharsets.ISO_8859_1))
      val conf = new Configuration()
      conf.set("fs.defaultFS", "file:///")
      val path = new Path(file.toUri)
      val len  = Files.size(file)
      for size <- Seq(37L, 128L, len) do
        val got = (0L until len by size).toVector.flatMap { s =>
          val rr  = new DblpXmlRecordReader
          val ctx = new TaskAttemptContextImpl(conf, new TaskAttemptID())
          rr.initialize(new FileSplit(path, s, math.min(size, len - s), Array.empty[String]), ctx)
          try
            Iterator.continually(rr.nextKeyValue()).takeWhile(identity)
              .map(_ => rr.getCurrentKey.get -> rr.getCurrentValue.toString).toVector
          finally rr.close()
        }
        assertEquals(got, whole(Mixed), s"split=$size")
    finally
      Files.deleteIfExists(file)
      Files.deleteIfExists(dir)
      ()
  }
