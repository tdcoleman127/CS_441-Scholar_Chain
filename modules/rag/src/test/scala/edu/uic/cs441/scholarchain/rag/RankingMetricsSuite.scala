package edu.uic.cs441.scholarchain.rag

import edu.uic.cs441.scholarchain.rag.eval.RankingMetrics.*

/** Known-answer tests for ranking-metrics-v1. Every expected value is computed by hand below. */
class RankingMetricsSuite extends munit.FunSuite:
  private val Eps = 1e-6

  // Relevant set {a, c, f}: a and f grade 2, c grade 1, f never retrieved. b, d, e, x grade 0.
  private val labels  = Map("a" -> 2, "b" -> 0, "c" -> 1, "f" -> 2)
  private val ranking = List("a", "b", "c", "d", "e")

  // Ideal DCG@3 over grades [2, 2, 1]: 3/log2(2) + 3/log2(3) + 1/log2(4) = 3 + 1.892789 + 0.5.
  private val idcg3 = 3.0 + 3.0 / (math.log(3) / math.log(2)) + 0.5

  test("Precision@K divides by K, also when K is larger than the ranking") {
    assertEqualsDouble(precisionAtK(ranking, labels, 1), 1.0, Eps)
    assertEqualsDouble(precisionAtK(ranking, labels, 3), 2.0 / 3, Eps)
    assertEqualsDouble(precisionAtK(ranking, labels, 5), 0.4, Eps)
    assertEqualsDouble(precisionAtK(ranking, labels, 10), 0.2, Eps)
  }

  test("Recall@K counts unretrieved relevant items in the denominator") {
    assertEqualsDouble(recallAtK(ranking, labels, 1), 1.0 / 3, Eps)
    assertEqualsDouble(recallAtK(ranking, labels, 3), 2.0 / 3, Eps)
    assertEqualsDouble(recallAtK(ranking, labels, 10), 2.0 / 3, Eps)
  }

  test("reciprocal rank uses the first relevant item within K") {
    assertEqualsDouble(reciprocalRankAtK(ranking, labels, 1), 1.0, Eps)
    val late = List("x", "c", "a")
    assertEqualsDouble(reciprocalRankAtK(late, labels, 1), 0.0, Eps)
    assertEqualsDouble(reciprocalRankAtK(late, labels, 3), 0.5, Eps)
    assertEqualsDouble(reciprocalRankAtK(List("x", "y", "z", "c"), labels, 10), 0.25, Eps)
  }

  test("nDCG@K with graded relevance matches hand-computed values") {
    // DCG@3 of [a, b, c] = 3/1 + 0 + 1/2 = 3.5; nDCG = 3.5 / 5.392789 = 0.649015.
    assertEqualsDouble(ndcgAtK(ranking, labels, 3), 3.5 / idcg3, Eps)
    assertEqualsDouble(ndcgAtK(ranking, labels, 3), 0.649015, Eps)
    assertEqualsDouble(ndcgAtK(ranking, labels, 1), 1.0, Eps)
    // K = 10 > list size: DCG stays 3.5, IDCG@10 = IDCG@3 (only three positive grades).
    assertEqualsDouble(ndcgAtK(ranking, labels, 10), 0.649015, Eps)
    // [x, c, a]: 0 + 1/log2(3) + 3/log2(4) = 0.630930 + 1.5 = 2.130930; / 5.392789 = 0.395144.
    assertEqualsDouble(ndcgAtK(List("x", "c", "a"), labels, 3), 0.395144, Eps)
    // A grade-1 item alone at rank 1 against an ideal grade-2 item: 1/3.
    assertEqualsDouble(ndcgAtK(List("c"), labels, 1), 1.0 / 3, Eps)
  }

  test("no relevant items: recall, MRR, nDCG, and precision are 0") {
    val none = Map("a" -> 0)
    for k <- List(1, 3, 10) do
      assertEqualsDouble(recallAtK(ranking, none, k), 0.0, Eps)
      assertEqualsDouble(reciprocalRankAtK(ranking, none, k), 0.0, Eps)
      assertEqualsDouble(ndcgAtK(ranking, none, k), 0.0, Eps)
      assertEqualsDouble(precisionAtK(ranking, none, k), 0.0, Eps)
      assertEqualsDouble(recallAtK(ranking, Map.empty, k), 0.0, Eps)
  }

  test("empty ranking scores 0 on every metric") {
    for k <- List(1, 5) do
      assertEqualsDouble(precisionAtK(Nil, labels, k), 0.0, Eps)
      assertEqualsDouble(recallAtK(Nil, labels, k), 0.0, Eps)
      assertEqualsDouble(reciprocalRankAtK(Nil, labels, k), 0.0, Eps)
      assertEqualsDouble(ndcgAtK(Nil, labels, k), 0.0, Eps)
  }

  test("ties: equal grades in any order give the same nDCG; rankByScore breaks ties by ID") {
    // [a, f, c] and [f, a, c] are both ideal orderings.
    assertEqualsDouble(ndcgAtK(List("a", "f", "c"), labels, 3), 1.0, Eps)
    assertEqualsDouble(ndcgAtK(List("f", "a", "c"), labels, 3), 1.0, Eps)
    assertEquals(rankByScore(List("b" -> 0.5, "a" -> 0.5, "c" -> 0.9)), List("c", "a", "b"))
    assertEquals(rankByScore(List("a" -> 0.5, "b" -> 0.5, "c" -> 0.9)), List("c", "a", "b"))
    intercept[IllegalArgumentException](rankByScore(List("a" -> Double.NaN)))
  }

  test("duplicates count once, at their first position") {
    assertEqualsDouble(precisionAtK(List("a", "a", "c"), labels, 3), 2.0 / 3, Eps)
    assertEqualsDouble(recallAtK(List("a", "a", "a"), labels, 3), 1.0 / 3, Eps)
  }

  test("invalid K or negative grades are rejected; mean of nothing is 0") {
    intercept[IllegalArgumentException](precisionAtK(ranking, labels, 0))
    intercept[IllegalArgumentException](ndcgAtK(ranking, Map("a" -> -1), 3))
    assertEqualsDouble(mean(Nil), 0.0, Eps)
    assertEqualsDouble(mean(List(1.0, 0.0, 0.5)), 0.5, Eps)
  }
