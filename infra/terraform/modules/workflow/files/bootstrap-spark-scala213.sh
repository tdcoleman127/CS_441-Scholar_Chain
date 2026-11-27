#!/usr/bin/env bash
# bootstrap-spark-scala213.sh: EMR bootstrap action (Phase 15 plan 8). Owner: infra-engineer.
# Terraform (modules/workflow, aws_s3_object.spark_bootstrap) uploads this file to
# s3://<artifacts bucket>/artifacts/spark-dist/bootstrap-spark-scala213.sh. The pipeline state machine
# passes it as a BootstrapAction only on its CreateClusterSparkScala213 path (execution input
# "sparkScala213Bootstrap": true, set by scripts/run-bounded-pipeline.sh for the Spark stages).
# It is never run by an agent or on a workstation.
#
# Why: EMR 7.14 ships Spark 3.5.x built for Scala 2.12; the sparkAnalytics jar is Scala 3 and needs
# the Scala 2.13 standard library. This installs a vanilla Apache Spark Scala 2.13 distribution beside
# EMR's Spark, from a tarball the human uploaded (no internet access at boot), verified against a
# pinned SHA-512.
#
# What it does on every node (primary and core; EMR also runs it on nodes added by managed scaling):
#   1. downloads the tarball from the artifacts bucket (instance profile; S3 gateway endpoint)
#   2. verifies its SHA-512 against argument 2, and refuses on any mismatch
#   3. unpacks it under /opt/scholarchain/dist, checks that it is a Scala 2.13 Spark distribution
#   4. removes the distribution's bundled Hadoop client jars, so Spark runs on EMR's own Hadoop and
#      EMRFS (the "Hadoop free" layout; s3:// stays EMRFS, as for the Hadoop stage)
#   5. installs /opt/scholarchain/bin/spark-submit-scala213, the wrapper the pipeline steps call
#      through command-runner.jar. At step time (not now: EMR installs Hadoop after bootstrap actions)
#      it sets HADOOP_CONF_DIR=/etc/hadoop/conf and SPARK_DIST_CLASSPATH from `hadoop classpath` plus
#      the EMRFS directories, then runs this distribution's spark-submit on YARN.
#
# Arguments: <dist s3 uri> <sha512 hex> <region>
# A nonzero exit makes EMR fail the node; if too many nodes fail, EMR terminates the cluster and the
# state machine's CreateCluster failure path runs. Output goes to the EMR log URI:
#   <log uri>/<cluster id>/node/<instance id>/bootstrap-actions/1/stdout.gz (and stderr.gz)

set -Eeuo pipefail
IFS=$'\n\t'

readonly TAG="scholarchain-spark-bootstrap"
readonly BASE="/opt/scholarchain"
readonly WRAPPER="$BASE/bin/spark-submit-scala213"
readonly DOWNLOAD_TIMEOUT_SECONDS=600

marker() { printf '[%s] %s\n' "$TAG" "$*"; }
fail() {
  printf '[%s] FAIL: %s\n' "$TAG" "$*" >&2
  exit 1
}

[[ $# -eq 3 ]] || fail "usage: bootstrap-spark-scala213.sh <dist s3 uri> <sha512 hex> <region> (got $# arguments)"
DIST_URI="$1"
SHA512="$2"
REGION="$3"
[[ "$DIST_URI" =~ ^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/artifacts/spark-dist/[A-Za-z0-9._-]+\.tgz$ ]] ||
  fail "dist URI must be s3://<bucket>/artifacts/spark-dist/<name>.tgz"
[[ "$SHA512" =~ ^[0-9a-f]{128}$ ]] || fail "sha512 must be 128 lowercase hex characters"
[[ "$REGION" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || fail "invalid region"

for tool in aws sha512sum tar timeout sudo mktemp; do
  command -v "$tool" >/dev/null 2>&1 || fail "required tool not found: $tool"
done

WORK="$(mktemp -d /tmp/scholarchain-spark.XXXXXX)"
trap 'rm -rf -- "$WORK"' EXIT

marker "STEP 1 BEGIN: download $DIST_URI"
timeout "$DOWNLOAD_TIMEOUT_SECONDS" aws s3 cp "$DIST_URI" "$WORK/dist.tgz" --region "$REGION" --only-show-errors ||
  fail "download failed or timed out after ${DOWNLOAD_TIMEOUT_SECONDS}s"
marker "STEP 1 OK: downloaded $(stat -c %s "$WORK/dist.tgz") bytes"

marker "STEP 2 BEGIN: verify SHA-512"
printf '%s  %s\n' "$SHA512" "$WORK/dist.tgz" | sha512sum -c --status - ||
  fail "SHA-512 mismatch: the tarball is not the pinned distribution; refusing to install"
marker "STEP 2 OK: SHA-512 matches the pinned value"

marker "STEP 3 BEGIN: unpack under $BASE/dist"
sudo rm -rf -- "$BASE/dist" "$BASE/spark"
sudo mkdir -p "$BASE/dist" "$BASE/bin"
sudo tar -xzf "$WORK/dist.tgz" -C "$BASE/dist" --no-same-owner
shopt -s nullglob
tops=("$BASE"/dist/*/)
((${#tops[@]} == 1)) || fail "expected exactly one top-level directory in the tarball, found ${#tops[@]}"
SPARK_DIST_HOME="${tops[0]%/}"
[[ -x "$SPARK_DIST_HOME/bin/spark-submit" ]] || fail "bin/spark-submit missing in $SPARK_DIST_HOME"
scala_jars=("$SPARK_DIST_HOME"/jars/scala-library-2.13.*.jar)
((${#scala_jars[@]} == 1)) || fail "not a Scala 2.13 Spark distribution (no jars/scala-library-2.13.*.jar)"
core_jars=("$SPARK_DIST_HOME"/jars/spark-core_2.13-*.jar)
((${#core_jars[@]} == 1)) || fail "not a Scala 2.13 Spark distribution (no jars/spark-core_2.13-*.jar)"
marker "STEP 3 OK: home=$SPARK_DIST_HOME scala_library=${scala_jars[0]##*/} spark_core=${core_jars[0]##*/}"

marker "STEP 4 BEGIN: remove bundled Hadoop client jars (EMR's Hadoop and EMRFS are used instead)"
removed=0
for j in "$SPARK_DIST_HOME"/jars/hadoop-client-api-*.jar "$SPARK_DIST_HOME"/jars/hadoop-client-runtime-*.jar \
  "$SPARK_DIST_HOME"/jars/hadoop-yarn-server-web-proxy-*.jar; do
  marker "REMOVE ${j##*/}"
  sudo rm -f -- "$j"
  removed=$((removed + 1))
done
((removed >= 2)) || fail "expected the hadoop-client-api and hadoop-client-runtime jars; removed $removed (unexpected layout)"
sudo ln -sfn "$SPARK_DIST_HOME" "$BASE/spark"
marker "STEP 4 OK: removed $removed jar(s); $BASE/spark -> $SPARK_DIST_HOME"

marker "STEP 5 BEGIN: install $WRAPPER"
sudo tee "$WRAPPER" >/dev/null <<'WRAPPER_EOF'
#!/usr/bin/env bash
# spark-submit-scala213: installed by the ScholarChain EMR bootstrap action (infra-engineer).
# Runs the Apache Spark Scala 2.13 distribution under /opt/scholarchain/spark on EMR's YARN, with
# EMR's Hadoop configuration, Hadoop jars, and EMRFS (s3://). All arguments go to spark-submit.
set -Eeuo pipefail
IFS=$'\n\t'
readonly TAG="spark-submit-scala213"
fail() {
  printf '[%s] FAIL: %s\n' "$TAG" "$*" >&2
  exit 3
}
export SPARK_HOME=/opt/scholarchain/spark
export HADOOP_CONF_DIR=/etc/hadoop/conf
export YARN_CONF_DIR=/etc/hadoop/conf
[[ -x "$SPARK_HOME/bin/spark-submit" ]] || fail "$SPARK_HOME/bin/spark-submit missing (bootstrap action did not run?)"
[[ -f "$HADOOP_CONF_DIR/core-site.xml" && -f "$HADOOP_CONF_DIR/yarn-site.xml" ]] || fail "EMR Hadoop configuration missing in $HADOOP_CONF_DIR"
command -v hadoop >/dev/null 2>&1 || fail "hadoop command not found (EMR Hadoop not installed?)"
if [[ -z "${JAVA_HOME:-}" ]]; then
  java_bin="$(readlink -f "$(command -v java)")" || fail "java not found and JAVA_HOME unset"
  JAVA_HOME="${java_bin%/bin/java}"
fi
export JAVA_HOME
shopt -s nullglob
emrfs=(/usr/share/aws/emr/emrfs/lib/emrfs-hadoop-assembly-*.jar)
((${#emrfs[@]} >= 1)) || fail "EMRFS assembly not found under /usr/share/aws/emr/emrfs/lib (s3:// would not resolve)"
hcp="$(hadoop classpath)" || fail "hadoop classpath failed"
extra=""
for d in /usr/share/aws/emr/emrfs/conf /usr/share/aws/emr/emrfs/lib /usr/share/aws/emr/emrfs/auxlib \
  /usr/share/aws/aws-java-sdk /usr/share/aws/aws-java-sdk-v2; do
  [[ -d "$d" ]] || continue
  if [[ "$d" == */conf ]]; then extra+=":$d"; else extra+=":$d/*"; fi
done
# Spark adds SPARK_DIST_CLASSPATH to the launcher, the YARN ApplicationMaster, and the executors
# (the same paths exist on every EMR node).
export SPARK_DIST_CLASSPATH="${hcp}${extra}"
printf '[%s] SPARK_HOME=%s JAVA_HOME=%s scala=%s emrfs=%s\n' "$TAG" "$SPARK_HOME" "$JAVA_HOME" \
  "$(cd "$SPARK_HOME/jars" && ls scala-library-*.jar)" "${emrfs[0]##*/}"
exec "$SPARK_HOME/bin/spark-submit" --master yarn \
  --conf "spark.yarn.jars=local:$SPARK_HOME/jars/*" \
  --conf spark.yarn.populateHadoopClasspath=true \
  --conf spark.driver.extraLibraryPath=/usr/lib/hadoop/lib/native \
  --conf spark.executor.extraLibraryPath=/usr/lib/hadoop/lib/native \
  --conf spark.yarn.appMasterEnv.JAVA_HOME="$JAVA_HOME" \
  --conf spark.executorEnv.JAVA_HOME="$JAVA_HOME" \
  "$@"
WRAPPER_EOF
sudo chmod 0755 "$WRAPPER"
bash -n "$WRAPPER" || fail "installed wrapper has a syntax error"
marker "STEP 5 OK: $WRAPPER installed"
marker "RESULT status=OK spark_home=$BASE/spark wrapper=$WRAPPER"
