# DBLP XML: schema note (source_type `dblp`)

Owner: dataset-engineer. Verified 2026-10-18 against the sources listed under each fact.
"Verified" means read on the official page or file. "Unverified" means it comes from the
sample design or from general knowledge and must be confirmed on the real dump before a parser
depends on it (hadoop-engineer owns the parser).

Schema version: dblp publishes no numbered schema version. The format is pinned by `dblp.dtd`,
dated May 10, 2023 in its header (sha256
`2d864498f9eef9298662df11e3874171ff24cd4a21ab5974f1369c90acdb1ef6`, retrieved 2026-10-18 and
again on 2026-11-27 with the same digest), and by the pinned release `dblp-2026-10-03.xml.gz`
(DOI 10.4230/dblp.xml.2026-10-03). The release's DOCTYPE names `SYSTEM "dblp-2023-06-28.dtd"`
(observed 2026-11-27, manifest limitations). Every entity in the dblp-real-10k extract is declared
in the committed `dblp.dtd`.

## Files

| File | Notes | Evidence |
|---|---|---|
| `dblp-YYYY-MM-DD.xml.gz` (monthly release) | Pinned snapshot, persistent DOI `10.4230/dblp.xml.YYYY-MM-DD`, with an MD5 file next to it | https://drops.dagstuhl.de/entities/artifact/10.4230/dblp.xml.2026-10-03 |
| `dblp.xml.gz` (rolling) | Updated daily; its `.md5` changes daily. Not used as a pinned snapshot | https://dblp.org/xml/ |
| `dblp.dtd` | Needed to resolve symbolic character entities. Dated May 10, 2023 in its header. Committed as `datasets/samples/dblp/dblp.dtd` | https://dblp.org/xml/dblp.dtd |

## Encoding (verified, https://dblp.org/xml/docu/dblpxml.pdf)

- The header declares `encoding="ISO-8859-1"`, but the file contains only bytes below 128, that is,
  pure ASCII. Every non-ASCII character is a symbolic entity declared in the DTD (for example
  `&uuml;`) or a numeric reference (for example `&#321;` for U+0141).
- Parsers must load the DTD to resolve symbolic entities. The DTD declares 68 entities, covering
  Latin-1 plus `reg`, `micro`, and `times`. Anything outside that set is a numeric reference.
- Quirk: the Java SAX parser in the JDK has an entity-expansion limit that the full dump exceeds
  (the doc mentions "a limit for handling symbolic entities"). The fix is the hadoop-engineer's
  decision.

## Record elements (verified, dblp.dtd)

Root `<dblp>` children: `article | inproceedings | proceedings | book | incollection | phdthesis |
mastersthesis | www | person | data`.

- Attributes on every record: `key` (REQUIRED), `mdate`, `publtype`, `cdate` (implied). `article`
  also has `reviewid` and `rating`.
- Fields (any order, repeatable): `author editor title booktitle pages year address journal
  volume number month url ee cdrom cite publisher note crossref isbn series school chapter publnr
  stream rel`.
- `author` and `editor` attributes: `aux bibtex orcid label type` (`editor` has no `bibtex`). The
  `orcid` attribute dates from 2016-10-01 (CHANGES.txt).
- `title` may contain markup: `sub sup i tt ref`. The title text has to be built from mixed
  content, not read as a single text node.
- **There is no `doi` element.** DOIs appear as `ee` URLs (`https://doi.org/<doi>` in the sample).
  The DTD has no DOI field, which is verified. The exact `ee` URL forms in the live dump are
  unverified.

## Fields ScholarChain uses

| Field | Use |
|---|---|
| `@key` | DBLP record key. The authoritative work ID in namespace `dblp` |
| record element name, `@publtype` | Work type. `publtype="informal"` marks CoRR or preprint records (unverified convention; it appears in the sample) |
| `author` (ordered), `author/@orcid` | Author mentions with position. ORCID iD if present |
| `editor` | Editor mentions (not coauthorship) |
| `title`, `year`, `journal`, `booktitle`, `volume`, `number`, `pages` | Work attributes |
| `ee` | Links. DOI and arXiv extraction |
| `crossref` | Link from an inproceedings record to its proceedings record |
| `mdate`, `cdate` | Change and creation dates. Used for incremental-update detection |
| `www` with `key="homepages/..."` | Person records: all `author` children are names of one person (primary first, then aliases). A `www` holding only `crossref` marks a redundant person ID that is equivalent to another (verified, dblpxml.pdf) |

The table above lists the intended uses. The current parser reads a subset of them (next section).

## Fields the code reads (hadoop parser)

Reading code: `modules/hadoop/src/main/scala/edu/uic/cs441/scholarchain/hadoop/DblpRecordParser.scala`
(`DblpEntities.fromDtd`, `readRaw`, `externalIds`, `venueKey`, `build`), read by dataset-engineer on
2026-11-30 in the working tree, where that file had uncommitted changes at the start of the
session. Linkage use: `SourceJobs.scala` (`ExactIds.keys`, Job 3) and `Blocking.scala` in the same
directory.

| Field | Type as read | Meaning and how the code uses it | Linkage |
|---|---|---|---|
| `dblp.dtd` `<!ENTITY name "&#NNN;">` | DTD text | Entity table. A record using an entity not declared there gives `undeclared-entity` | no |
| record element name | string | Record type. `article`, `inproceedings`, `proceedings`, `book`, `incollection`, `phdthesis`, `mastersthesis` are ingested. `www`, `person`, `data` give `unsupported-record-type`; any other name gives `unknown-record-type` | no |
| `@key` | string, case-sensitive | Work ID `work:dblp:<key>`. Missing gives `missing-key`. A key of exactly three segments that starts with `conf/<x>/` or `journals/<x>/` also gives the venue ID in namespace `dblp` | **exact key** (`dblp`); venue is a match feature (`sameVenue`) |
| `author` (ordered) | string, all descendant text, whitespace collapsed | Mention name. Empty names are skipped. Document order is the author position | blocking key and match feature |
| `author/@orcid` | string | Normalized ORCID. An invalid value is dropped (no `invalidOrcid` for dblp) | **exact key** (mention scope, `orcid:<iD>`) |
| `title` | mixed content | All descendant text concatenated (markup tags dropped, their text kept), whitespace collapsed. Missing or empty gives `missing-title` | blocking key and match feature |
| `year` | string | Integer if it parses, else no year (`20x4` gives no year, not a rejection) | match feature (`yearGap`) |
| `ee` (repeatable) | string URL | Contains `doi.org/` (any case): DOI. Starts with `https://arxiv.org/abs/` (any case): arXiv ID. Other URLs are ignored (`http://arxiv.org/abs/` is not matched) | **exact keys** (`doi`, `arxiv`) |
| `journal` or `booktitle` (first one) | string | Read, but not written to any output | no |
| `crossref`, `url` | string | Read, but not written to any output | no |

Not read by the current parser: `editor` and `editor/@orcid`, `@mdate`, `@cdate`, `@publtype`,
`volume`, `number`, `pages`, and the other DTD fields. `www` person records are rejected, so person
IDs and aliases are not read.

## Homonyms and person IDs (verified, dblpxml.pdf section "Homonyms and Synonyms")

- dblp "optionally append[s] a space character and a four digit number to names" to separate
  homonymous persons, for example `Chen Li 0002`. The number is part of the name string inside
  `<author>`. **Treat `Ada Sample`, `Ada Sample 0001`, and `Ada Sample 0002` as different dblp
  name identities.** The unsuffixed name may still hide several people (dblp: "In many cases
  homonyms remain undetected").
- Person records: `www key="homepages/<x>/<y>"` with title `Home Page` (the 2009 doc writes
  "HomePage"). Secondary `author` names are aliases. The person ID is the key without the
  `homepages/` prefix.
- Matching policy (how much to trust suffixes and aliases) belongs to entity-resolution-engineer.

## Linkage keys

| Key | Core namespace | Where | Normalization note (policy owner: entity-resolution-engineer) |
|---|---|---|---|
| DBLP key | `dblp` | `@key` | Case-sensitive, used as-is |
| DOI | `doi` | `ee` with `doi.org/` prefix | Strip the resolver prefix. DOIs are case-insensitive, so compare in lowercase |
| arXiv ID | `arxiv` | `ee` with `arxiv.org/abs/`; key pattern `journals/corr/abs-YYMM-NNNNN` | Unverified pattern on the live dump |
| ORCID iD | `orcid` | `author/@orcid` | Bare form `0000-0000-0000-000X`. Validate the ISO 7064 11,2 check digit. Used only as dblp carries it (HD-03-01) |
| DBLP person ID | none | `www/@key` | From `homepages/...`. No core namespace: core researcher IDs are hashed. Kept as a source record ID |

## Human decisions (human decision, phase 03 human gate, 2026-10-18)

- **HD-03-01, ORCID Public Data File excluded.** ORCID iDs come only from `author/@orcid` and
  `editor/@orcid` as dblp carries them. No ORCID profile data is fetched.
- **HD-03-02, affiliations institution-level only at runtime.** Person records can carry
  `<note type="affiliation">` (the DTD gives `note` an implied `type` attribute). These raw
  strings may be used in batch only, for example as entity-resolution features, and are dropped
  before Neptune, DynamoDB, S3 Vectors, and any runtime-facing export. dblp has no resolved
  institution IDs, so nothing affiliation-related reaches runtime from dblp.
- **HD-03-04, confirmation download approved in principle, not run.** It will confirm the `ee` URL
  forms, the CoRR key pattern and `publtype="informal"`, and the uncompressed size and record
  count. dblp's only verified artifact is the 1.03 GB release file.
- **HD-03-06, dblp confirmation-download limit raised for now** (phase 03 human gate, Round 2:
  "DBLP test download limit can be increased for now"). Bound: 1200000000 bytes, which covers
  1.03 GB read as 1.035 GiB at worst (1111322788 bytes) with about 8 percent headroom. It closes
  `Q-dblp-confirmation-bound`. The download is human-invoked only, because docs/agents.md
  section 7b blocks `fetch.sh --full` for every agent:
  `bash datasets/scripts/fetch.sh dblp --full --max-bytes 1200000000 --dest "$SCHOLARCHAIN_DATA_DIR"`.
- **HD-03-05.** DBLP's uncompressed size and record count stay open (`Q-dblp-size`).

## Quirks the samples exercise

- `datasets/samples/dblp/dblp-sample.xml` has 10 root records: the same work as a conference
  version and a CoRR version, a 24-author article, a record missing `year` and `ee`, a record
  missing the REQUIRED `key` with a non-numeric year `20x4` (well-formed, but invalid against the
  DTD), homonym names, symbolic and numeric entities (`&#7877;`), title markup, person records
  with aliases and a crossref alias.
- `datasets/samples/dblp/dblp-malformed.xml` is not well-formed: an undeclared entity
  (`&notdeclared;`) and a truncated final record. Note: expat skips undeclared entities when an
  external DTD is in use, so only the truncation makes it fail in Python. Xerces in Java reports
  the undeclared entity as fatal.
