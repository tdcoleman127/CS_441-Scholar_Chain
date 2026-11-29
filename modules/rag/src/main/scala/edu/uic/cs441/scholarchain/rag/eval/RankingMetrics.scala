package edu.uic.cs441.scholarchain.rag.eval

/**
 * Pure ranked-retrieval metrics (ranking-metrics-v1), used only by the offline retrieval
 * evaluation. Nothing in the runtime calls them, so they change no answer.
 *
 * Conventions, fixed for this version:
 *   - A ranking is an ordered list of item IDs. Duplicates count once, at their first position.
 *   - `labels` maps item ID to a graded relevance (0 = not relevant). An item absent from `labels`
 *     has grade 0. An item is relevant when its grade is above 0. Negative grades are rejected.
 *   - `k` must be at least 1. When `k` is larger than the ranking, the missing positions count as
 *     non-relevant: Precision@K still divides by `k`.
 *   - When no item is relevant (no positive grade), Recall@K, MRR@K, and nDCG@K are 0.0.
 *   - nDCG uses gain `2^grade - 1` and discount `log2(rank + 1)`; the ideal DCG sorts all positive
 *     grades in `labels` (retrieved or not) in descending order. It does not depend on how items of
 *     equal grade are ordered.
 */
object RankingMetrics:
  val Version: String = "ranking-metrics-v1"

  private def check(k: Int, labels: Map[String, Int]): Unit =
    require(k >= 1, s"k must be at least 1, got $k")
    require(labels.values.forall(_ >= 0), "relevance grades must be non-negative")

  private def topK(ranking: Seq[String], k: Int): List[String] = ranking.distinct.take(k).toList

  private def grade(labels: Map[String, Int], id: String): Int = labels.getOrElse(id, 0)

  private def relevantCount(labels: Map[String, Int]): Int = labels.values.count(_ > 0)

  def precisionAtK(ranking: Seq[String], labels: Map[String, Int], k: Int): Double =
    check(k, labels)
    topK(ranking, k).count(grade(labels, _) > 0).toDouble / k

  def recallAtK(ranking: Seq[String], labels: Map[String, Int], k: Int): Double =
    check(k, labels)
    val total = relevantCount(labels)
    if total == 0 then 0.0 else topK(ranking, k).count(grade(labels, _) > 0).toDouble / total

  /** Reciprocal rank of the first relevant item within the top `k`, else 0.0. */
  def reciprocalRankAtK(ranking: Seq[String], labels: Map[String, Int], k: Int): Double =
    check(k, labels)
    topK(ranking, k).indexWhere(grade(labels, _) > 0) match
      case -1 => 0.0
      case i  => 1.0 / (i + 1)

  private def dcg(grades: Seq[Int]): Double =
    grades.zipWithIndex.map((g, i) => (math.pow(2.0, g) - 1.0) / log2(i + 2.0)).sum

  private def log2(x: Double): Double = math.log(x) / math.log(2.0)

  def ndcgAtK(ranking: Seq[String], labels: Map[String, Int], k: Int): Double =
    check(k, labels)
    val ideal = dcg(labels.values.filter(_ > 0).toList.sorted(Ordering[Int].reverse).take(k))
    if ideal == 0.0 then 0.0 else dcg(topK(ranking, k).map(grade(labels, _))) / ideal

  /** Arithmetic mean; 0.0 for no values (macro average over questions). */
  def mean(values: Seq[Double]): Double = if values.isEmpty then 0.0 else values.sum / values.size

  /**
   * Turns scored items into a ranking: higher score first, equal scores broken by item ID
   * (ascending), so a tie never depends on input order. Non-finite scores are rejected.
   */
  def rankByScore(scored: Seq[(String, Double)]): List[String] =
    require(scored.forall((_, s) => !s.isNaN && !s.isInfinite), "scores must be finite")
    scored.sortBy((id, s) => (-s, id)).map(_._1).distinct.toList
