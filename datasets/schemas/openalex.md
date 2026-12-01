# OpenAlex works: schema note (source_type `openalex`)

Owner: dataset-engineer. Verified 2026-10-18 unless marked unverified.

Schema version: no published schema version for the works entity was found on the pages read.
The format is pinned by the OpenAlex snapshot JSON Lines layout (`s3://openalex/data/jsonl/`;
the release itself is not pinned yet, `Q-openalex-snapshot-pin`) and, for bounded lookups, by the
REST API endpoint `https://api.openalex.org/works/doi:<doi>`, with fields as documented on
2026-10-18 (https://help.openalex.org/data/works/attributes/). The API root reports
`"version": "0.1"` (https://api.openalex.org/, read 2026-11-30). Its meaning is not documented on
the pages read, so it is recorded as context, not as a works schema version.

## Snapshot layout (verified, https://help.openalex.org/download-all-data/openalex-snapshot)

- Bucket `s3://openalex/` (public, `--no-sign-request`), data under `data/`. The license and
  release notes are at the bucket root (`LICENSE.txt`: CC0 1.0 text).
- Two complete formats: gzip JSON Lines under `/data/jsonl/` and snappy Parquet under
  `/data/parquet/`. Downloading both doubles the transfer, so ScholarChain uses JSON Lines only.
- Each entity folder has `updated_date=YYYY-MM-DD/` partitions with `part_0000.*`,
  `part_0001.*`, and so on, up to 400,000 records each. A partition holds the records that last
  changed on that date. The works folder also has a `deleted_ids.csv.gz` deletion log.
- Manifests: a combined `manifest.json` per format and one per entity, with `record_count` and
  `content_length`. **No checksums are documented.** The manifest is written last, so a present
  manifest means the format is complete. The exact manifest paths are unverified. List the
  bucket at download time.
- Releases (read 2026-11-30, not a pin): the bucket's `RELEASE_NOTES.txt`
  (https://openalex.s3.amazonaws.com/RELEASE_NOTES.txt) lists releases by date. Its three most
  recent entries are `RELEASE 2026-10-14`, `RELEASE 2026-09-23` ("quarterly snapshot with bug
  fixes and improvements", no field changes noted), and `RELEASE 2026-06-25` (corresponding-author
  re-derivation, `corresponding_institution_ids`). No entry states a schema version. The snapshot
  page states its sizes "As of the September 2026 release". The ScholarChain pin stays open
  (`Q-openalex-snapshot-pin`).
- Snapshot versus API (verified 2026-11-30 on the snapshot page): "Snapshots written before 27
  October 2026, including the public release of 14 October 2026" store each location's `id`
  without its namespace (`10.7717/peerj.4375`, not `doi:10.7717/peerj.4375`) and give a work with
  no open copy an all-null `best_oa_location` object instead of `null`. "Daily snapshots from 27
  October 2026 and public releases from January 2027 match the API." The current normalizer reads
  neither location `id` nor `best_oa_location`.

## Work fields

| Field | Status | Use |
|---|---|---|
| `id` | verified: URL form `https://openalex.org/W...` | Work ID, namespace `openalex`. Store the short form `W...` |
| `doi` | verified: "the canonical external ID for works"; URL form seen in practice | DOI linkage. Strip `https://doi.org/`, lowercase |
| `ids` | verified: "all known external identifiers ... as URIs where possible; keys for unknown IDs are omitted" | Extra IDs (`openalex`, `doi`, `mag`, `pmid` per the API record for 10.7717/peerj-cs.421) |
| `title`, `display_name` | verified (identical; nullable) | Title |
| `publication_year` | verified: integer | Year |
| `type` | verified: e.g. article, preprint, dataset, paratext | Work type |
| `authorships[]` | verified: "Authorship objects, each pairing an author with their institution(s) and role" | Author mentions |
| `authorships[].author_position` | unverified name; values first/middle/last observed through the API summary | Position |
| `authorships[].author.{id, display_name, orcid}` | unverified subfield names | Author ID (namespace `openalex`, `A...`), name, ORCID URL |
| `authorships[].raw_author_name` | unverified | Name as printed. May differ from `display_name` (Unicode normalization, initials) |
| `authorships[].institutions[].id`, `.ror` | unverified subfield names | Resolved institution links (namespaces `openalex`, `ror`). **Runtime-allowed with the work's `publication_year`** (HD-03-02) |
| `authorships[].institutions[].display_name`, `raw_affiliation_strings` | unverified | **Batch only** (HD-03-02): entity-resolution features; dropped before runtime stores |
| `authorships[].is_corresponding` | verified indirectly (`corresponding_author_ids` lists authors with `is_corresponding: true`) | Not used for graph edges |
| `referenced_works` | verified: OpenAlex IDs this work cites | Citation evidence |
| `updated_date` | verified: ISO 8601 UTC timestamp of the last change | Incremental updates |

Before hadoop-engineer writes the parser, verify the unverified subfield names against one
`part_0000.gz` from the pinned snapshot. That is a bounded download, so it needs approval.

## Fields the code reads (hadoop normalizer)

Reading code: `modules/hadoop/src/main/scala/edu/uic/cs441/scholarchain/hadoop/SourceNormalizers.scala`
(`openAlex`, `openAlexTopic`, `invertedAbstract`), read by dataset-engineer on 2026-11-30.
Linkage use: `SourceJobs.scala` (`ExactIds.keys`, Job 3: the work's own ID, its external IDs, and
mention ORCIDs are the only exact keys) and `Blocking.scala` (title, names, year, and venue are
blocking keys or match features, not exact keys), both in the same directory. "Documented" means
read on https://help.openalex.org/data/works/attributes/ on 2026-11-30. modules/entity-resolution
reads no raw source fields.

| Field | Type | Meaning and how the code uses it | Linkage |
|---|---|---|---|
| `id` | string, URL form (documented) | Work ID, normalized to `W...`. Missing or invalid gives `missing-key` | **exact key** (`openalex:W...`) |
| `title`, then `display_name` | string, nullable (documented) | Title, markup stripped. Both null gives `missing-title` | blocking key and match feature |
| `publication_year` | integer (documented) | Year. A non-null non-number gives `schema-failure` | match feature (`yearGap`) |
| `doi`, then `ids.doi` | string, URL form (documented) | DOI, normalized by `IdFormat` | **exact key** (`doi`) |
| `ids.pmid` | string (documented key of `ids`) | PubMed ID | **exact key** (`pmid`) |
| `type` | string, "Every work has exactly one" (documented) | Record type; `unknown` when absent | no |
| `primary_location` | object, "The location holding the best (closest to the version of record) copy" (documented) | Container of `source` below | no |
| `primary_location.source.id` | string (subfield name **unverified**: not named on the attributes page) | Venue ID in namespace `openalex` | match feature (`sameVenue`), not an exact key |
| `primary_location.source.display_name` | string (subfield name **unverified**) | Venue name (`WorkExtra.venueName`) | no |
| `topics[]` | list, "The work's three most likely topics, best first, each with a `score`" (documented) | Each entry's `id` (namespace `openalex`) and `display_name` become a work topic ID and a core Topic record. A label without a valid ID gets a hashed `topic:sc1:` ID. `score` is not read | no |
| `topics[].id`, `topics[].display_name` | string (subfield names **unverified**: not named on the attributes page) | See `topics[]` | no |
| `concepts[]` | list; **deprecated**, "superseded by topics (still present)" (documented) | Read like `topics[]` (`id`, `display_name`) and merged with it | no |
| `abstract_inverted_index` | object, "The abstract as an inverted index — each word mapped to its positions" (documented) | Rebuilt to text by sorting words by position (`WorkExtra.abstractText`). Null or empty means no abstract. CC0 under OpenAlex | no |
| `referenced_works[]` | list of work ID URLs (documented) | Cited works as `work:openalex:W...` (`WorkExtra.referencedWorkIds`) | citation evidence, not an exact key |
| `authorships[]` | list (documented) | Array order is the author position. `author_position` is **not read** | no |
| `authorships[].raw_author_name`, then `.author.display_name` | string (**unverified**) | Mention name. An authorship with neither is skipped | blocking key and match feature |
| `authorships[].author.orcid` | string, ORCID URL (**unverified**) | Normalized ORCID. An invalid value is kept as `MentionExtra.invalidOrcid` | **exact key** (mention scope, `orcid:<iD>`) |
| `authorships[].author.id` | string (**unverified**) | `openalex:A...` source author ID (`MentionExtra.sourceAuthorId`) | entity-resolution evidence, not an exact key |
| `authorships[].raw_affiliation_strings[]` | list of string (**unverified**) | Joined with `; ` into the mention's `affiliationText`. Batch only (HD-03-02) | no |
| `authorships[].institutions[].ror`, then `.id` | string (**unverified**) | Institution ID (`ror` preferred, else `openalex`), `MentionExtra.institutionIds` | no exact key; runtime-allowed with the year (HD-03-02) |
| `authorships[].institutions[].display_name` | string (**unverified**) | Label of the core Institution record emitted with the ID. HD-03-02 says institution display names are batch only | no |

Documented but **not read** by the current normalizer: `updated_date`, `authorships[].author_position`,
`authorships[].is_corresponding`, `ids.mag`, `topics[].score`, `best_oa_location`, location `id`.
The committed sample does not carry `primary_location`, `topics`, `concepts`, or
`abstract_inverted_index`.

## Linkage keys

| Key | Core namespace | Field |
|---|---|---|
| DOI | `doi` | `doi` (to DBLP `ee`, Crossref `DOI`, OpenCitations `doi:`) |
| OpenAlex work ID | `openalex` | `id` |
| OpenAlex author ID | `openalex` (but core researcher IDs take no namespace) | `authorships[].author.id` |
| ORCID | `orcid` | `authorships[].author.orcid`, used only as carried (HD-03-01) |
| PMID | `pmid` | `ids.pmid` |
| OpenAlex institution ID | `openalex` | `authorships[].institutions[].id` |
| ROR | `ror` | `authorships[].institutions[].ror` |

MAG appears in `ids` but has no core namespace and is not used.

## Human decisions (human decision, phase 03 human gate, 2026-10-18)

- **HD-03-01:** ORCID iDs only as OpenAlex carries them. No ORCID profile data.
- **HD-03-02:** only resolved institution links (OpenAlex institution ID or ROR) with a year may
  reach runtime stores. `raw_affiliation_strings` and institution display names are batch only and
  are dropped before Neptune, DynamoDB, S3 Vectors, and any runtime-facing export.
- **HD-03-04:** confirmation download approved in principle, not run: a few hundred works by DOI
  through `fetch-by-id.sh openalex` (cap 500) to confirm the unverified subfields above.
- **HD-03-05:** the snapshot pin stays open (`Q-openalex-snapshot-pin`).

## Quirks the sample exercises (`datasets/samples/openalex/openalex-works-sample.jsonl`)

- The DOI in uppercase (`10.5555/SC441.0001`) while DBLP and Crossref use lowercase. Comparison
  must ignore case.
- `raw_author_name` in Unicode NFD (`Jürgen`) while `display_name` is NFC (`Jürgen`).
- An ASCII-folded raw name (`Zoe Ibanez`) next to the accented display name.
- `doi: null`, `title: null`, and empty `authorships`.
- Title with HTML markup (`H<sub>2</sub>`).
- One truncated, malformed line (the 4th line).
