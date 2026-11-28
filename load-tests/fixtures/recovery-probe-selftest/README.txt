Offline self-test fixture for load-tests/recovery-probe.sh (bash load-tests/recovery-probe.sh --self-test).
Owner: experiment-engineer. Synthetic data only; nothing here was observed from AWS or the API.

health.csv           11 valid polls and 1 malformed row:
                     200 x3 (00:00:00-02), 502 (03), 503 (04), malformed, 503 (05), 000 (07.5, a 2500 ms gap),
                     200 (08.5), 503 flap (09.5), 200 (10.5), 200 (11.5)
ecs-samples.csv      initial task aaaa1111; replacement bbbb2222 first seen at 00:00:05.100Z; one failed sample (aws_exit 255)
ecs-tasks.txt        tab-separated; CLI-style timestamps at -06:00 (converted to UTC by the derivation)
recovery-window.txt  stable_polls=2, end_reason RECOVERED_STABLE
summary.expected     computed by hand:
  polls_total 11, polls_200 6 (seq 1,2,3,8,10,11), polls_non200 5 (seq 4,5,6,7,9), malformed 1
  poll_gap_max_ms 2500 (05.000 -> 07.500)
  last 200 before outage 02.000; first non-200 03.000; first 200 after 08.500
  outage statuses (seq 4-7) 000:1, 502:1, 503:2; non200_after_recovery 1 (seq 9)
  client_downtime_ms 8500-3000 = 5500; upper bound 8500-2000 = 6500
  trailing 200 polls 2 >= stable_polls 2 -> stable yes
  ECS: 4 ok samples, 1 failed; desired 1/1; running 0/1
  old task stoppingAt 18:00:02.400-06:00 = 00:00:02.400Z, stoppedAt 00:00:04.900Z
  new task createdAt 00:00:04.000Z, startedAt 00:00:06.250Z
  stop_to_first_non200 3000-2400 = 600; stop_to_new_started 6250-2400 = 3850
  new_started_to_healthz_200 8500-6250 = 2250; stop_to_healthz_200 8500-2400 = 6100
The no-outage, not-recovered, no-tasks, and wrong-header variants are built inline in self_test.
