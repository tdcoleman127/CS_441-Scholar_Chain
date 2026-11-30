package edu.uic.cs441.scholarchain.rag.embedding

import edu.uic.cs441.scholarchain.storage.vectors.EmbeddingSupplier
import java.text.Normalizer
import scala.util.hashing.MurmurHash3

/**
 * Embedding model versions, recorded on every vector (`modelVersion` metadata) and every answer.
 * The fake has its own version so fake vectors can never be mistaken for, or retrieved with,
 * production ones: retrieval always filters on the embedder's `modelVersion`.
 */
object EmbeddingModels:
  /**
   * Production embedding model ID on Bedrock. No Bedrock client calls it yet (only the fake
   * embedder exists).
   *
   * Why this is a pinned code constant rather than a configuration default: it is a contract value
   * for the stored corpus, not a tuning knob. The model that produced a vector is recorded as its
   * `modelVersion` metadata. Semantic retrieval filters every query on the embedder's
   * `modelVersion` and rejects hits whose metadata disagrees (`SemanticContext`). Ingestion skips a
   * chunk only when both its `textHash` and its `modelVersion` are unchanged (storage
   * `EmbeddingIngestion`). If the model changed through a config flip, every stored vector would
   * stop matching retrieval (silent empty semantic context) until the whole corpus was re-embedded.
   * So a model change is a versioned migration: change this constant in a reviewed commit, re-embed
   * the corpus, and record the new version on every answer. It is not an environment edit.
   *
   * The core configuration key `models.embedding-model-id` (env `SCHOLARCHAIN_EMBEDDING_MODEL_ID`,
   * set by Terraform) names the model the deployment is permitted to call (Bedrock IAM is scoped to
   * that one ARN). The intended contract, not yet enforced because no Bedrock client exists, is
   * that a production embedder refuses to start unless the configured ID equals this constant.
   *
   * Source of the value: human gate phase-12 decision D13 (docs/agent-runs/phase-12/human-gate.md,
   * "must match modules/rag") and the phase-12 work order (docs/agent-runs/phase-12/prompt.md:
   * Amazon Nova 2 Multimodal Embeddings, 1024 dimensions, synchronous InvokeModel for text). The
   * Terraform default `embedding_model_id` (infra/terraform/envs/dev/variables.tf), the Bedrock IAM
   * scope, and `SCHOLARCHAIN_EMBEDDING_MODEL_ID` use the same ID; a rag test asserts this constant
   * equals the Terraform default.
   *
   * What was verified, and how: the model ID string appears on the official Bedrock model card for
   * Amazon Nova Multimodal Embeddings (lifecycle Active), checked by the orchestrator on
   * 2026-11-30. The 1024 dimension was not re-verified then (the supported-dimensions page could
   * not be fetched); it rests on the phase-12 record, which the orchestrator checked against the
   * Bedrock model cards on 2026-11-19. The model has never been invoked from this code.
   */
  val ProductionModelId: String = "amazon.nova-2-multimodal-embeddings-v1:0"

  /**
   * Vector dimension, tied to the S3 Vectors index definition. Every index is created with
   * dimension 1024 (Terraform `embedding_dimension` validates `== 1024`, decision D13), and index
   * attributes cannot change in place (ForceNew), so changing this means new indexes and a full
   * re-embed, not a config change. The value 1024 for the production model rests on the phase-12
   * record (see `ProductionModelId`), not on a check made on 2026-11-30.
   */
  val ProductionDimension: Int = 1024
  val FakeModelVersion: String = "scholarchain-fake-hashed-bow-v1"
  val FakeDimension: Int       = 256
  val MaxTextsPerCall: Int     = 100

/** Embedder port. `embed` returns one vector of `dimension` floats per text, in order. */
trait Embedder:
  def modelVersion: String
  def dimension: Int
  def embed(texts: Seq[String]): Either[String, Seq[Vector[Float]]]

object Embedder:
  /** Adapts the port to storage's ingestion function (storage holds no model client). */
  def toSupplier(e: Embedder): EmbeddingSupplier =
    EmbeddingSupplier(e.modelVersion, e.dimension, texts => e.embed(texts))

/**
 * Deterministic fake: a signed, hashed bag of tokens, L2-normalized. Texts that share tokens get
 * similar vectors, so nearest-neighbor tests are meaningful. Tokens are NFC-lowercased runs of
 * letters and digits; the bucket and sign come from MurmurHash3 with fixed seeds (stable across
 * JVMs). A text with no token is refused (Left), never embedded as a zero vector.
 */
final class HashedBagOfTokensEmbedder(
    val dimension: Int = EmbeddingModels.FakeDimension,
    val modelVersion: String = EmbeddingModels.FakeModelVersion
) extends Embedder:
  require(dimension >= 8, "dimension must be at least 8")

  def tokens(text: String): List[String] =
    Normalizer
      .normalize(text, Normalizer.Form.NFC)
      .toLowerCase(java.util.Locale.ROOT)
      .split("[^\\p{L}\\p{N}]+")
      .toList
      .filter(_.nonEmpty)

  private def one(text: String): Either[String, Vector[Float]] =
    val ts = tokens(text)
    if ts.isEmpty then Left("text has no tokens")
    else
      val acc = new Array[Double](dimension)
      ts.foreach { t =>
        val bucket = Math.floorMod(MurmurHash3.stringHash(t, 0x5c1a1), dimension)
        val sign   = if (MurmurHash3.stringHash(t, 0x0b5e7) & 1) == 0 then 1.0 else -1.0
        acc(bucket) += sign
      }
      val norm = math.sqrt(acc.map(x => x * x).sum)
      if norm == 0 then Left("text tokens cancel out")
      else Right(acc.toVector.map(x => (x / norm).toFloat))

  def embed(texts: Seq[String]): Either[String, Seq[Vector[Float]]] =
    if texts.size > EmbeddingModels.MaxTextsPerCall then
      Left(s"at most ${EmbeddingModels.MaxTextsPerCall} texts per call")
    else
      texts.zipWithIndex.foldLeft[Either[String, Vector[Vector[Float]]]](Right(Vector.empty)) {
        case (Left(e), _)         => Left(e)
        case (Right(acc), (t, i)) => one(t).left.map(e => s"text $i: $e").map(acc :+ _)
      }
