package edu.uic.cs441.scholarchain.rag

import edu.uic.cs441.scholarchain.rag.embedding.EmbeddingModels
import java.nio.charset.StandardCharsets
import java.nio.file.{Files, Path, Paths}

/**
 * Follow-up P12-F1: the pinned production embedding model is the one ratified in human gate
 * phase-12 decision D13, and it agrees with the Terraform defaults that scope Bedrock IAM and size
 * every S3 Vectors index. The Terraform file is read as plain text (no new dependency); the test
 * walks up from the working directory to the repository root, so it fails loudly rather than
 * skipping if the file cannot be found.
 */
class EmbeddingModelPinSuite extends munit.FunSuite:

  private val D13ModelId   = "amazon.nova-2-multimodal-embeddings-v1:0"
  private val D13Dimension = 1024

  test("P12-F1: production embedding model and dimension are the D13 values") {
    assertEquals(EmbeddingModels.ProductionModelId, D13ModelId)
    assertEquals(EmbeddingModels.ProductionDimension, D13Dimension)
    assert(!EmbeddingModels.ProductionModelId.contains("titan"))
  }

  private val VariablesTf = Paths.get("infra", "terraform", "envs", "dev", "variables.tf")

  private def repoRoot: Option[Path] =
    Iterator
      .iterate(Paths.get(System.getProperty("user.dir")).toAbsolutePath)(_.getParent)
      .takeWhile(_ != null)
      .find(p =>
        Files.isRegularFile(p.resolve("build.sbt")) && Files.isRegularFile(p.resolve(VariablesTf))
      )

  private def variablesTf: String =
    val root = repoRoot.getOrElse(fail(s"repository root with $VariablesTf not found"))
    new String(Files.readAllBytes(root.resolve(VariablesTf)), StandardCharsets.UTF_8)

  private def defaultOf(variable: String, valuePattern: String): Option[String] =
    val re = ("(?s)variable\\s+\"" + variable + "\"\\s*\\{[^}]*?default\\s*=\\s*" + valuePattern).r
    re.findFirstMatchIn(variablesTf).map(_.group(1))

  test("P12-F1: the pinned model ID equals the Terraform embedding_model_id default") {
    assertEquals(
      defaultOf("embedding_model_id", "\"([^\"]+)\""),
      Some(EmbeddingModels.ProductionModelId)
    )
  }

  test("P12-F1: the pinned dimension equals the Terraform embedding_dimension default") {
    assertEquals(
      defaultOf("embedding_dimension", "([0-9]+)"),
      Some(EmbeddingModels.ProductionDimension.toString)
    )
  }
