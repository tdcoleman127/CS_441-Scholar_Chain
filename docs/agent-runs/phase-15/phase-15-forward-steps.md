What's left
Phase 15. Every EMR run below depends on attempt 4 succeeding.

Plan 4, your apply, a jar rebuild, then attempt 4 (hadoop).
Your entity-resolution step (ResolveMain), then the Spark part-a and part-b runs.
F1 (invalid config, a fast failure test) and B (burst and scaling, about 40 minutes).
D (query load against the deployed API). This needs no EMR and can run in parallel.
A plan to turn NAT off, your apply, manifests and metrics filled in, a review, and a commit.
E9 (real DBLP data and a second run). I recommend cutting this.
Phase 16:

Record the R04 gold-set result.
Check graph correctness on the EMR output.
Write up performance and elasticity from B and D.
Run the question-set evaluation against the fixture API.
Write docs/evaluation.md.
Your ratings.
Review.
Phase 17: final report, demo script, release manifest, final review, cleanup.

How far we are
Phase 15: about 40% done. All the setup work is finished, and the EMR runs are what remain. If attempt 4 works, that's about 4 to 6 hours of elapsed time, mostly waiting on EMR and on your steps.
Phase 16: about 2 to 3 hours.
Phase 17: about 2 hours.
My recommendation, given the usage limit and the deadline
Set a hard cutoff at attempt 4. If it fails, stop the EMR work, report Experiment A as blocked with all four attempts as evidence (the project rules accept negative results), turn NAT off, and move on to Phase 16 using the offline and fixture results.
Cut E9 regardless.
Run D as soon as plan 4 is applied, since it doesn't need EMR.
Your next step is unchanged: make the two commits from report 30, then reply "committed" and plan 4 starts