# Crossref works: schema note (source_type `crossref`)

Owner: dataset-engineer. Verified 2026-10-18 unless marked unverified.

Schema version: Crossref REST API `message-version` `1.0.0` (envelope `message-type` `work`), read
from https://api.crossref.org/works/10.5555/12345678 on 2026-11-30. Field definitions follow
api_format.md (retrieved 2026-10-18, see below). The committed sample stores only the `message`
object, so it carries no envelope and no `message-version`. `fetch-by-id.sh crossref` keeps the
envelope, so every fetched response records its own `message-version`.

## Access paths

- **REST API, bounded (the phase-03 default):** `https://api.crossref.org/works/<doi>` returns
  `{"message": {...work...}}`. Verified by fetching `10.5555/12345678`, a record from the
  Crossref test publisher ("Test accounts", member 7822, prefix 10.5555). Polite pool: send a
  `mailto` contact (https://www.crossref.org/documentation/retrieve-metadata/rest-api/).
  `fetch-by-id.sh crossref` stores the raw response, envelope included.
- **Public data file: not used** (HD-03-03, human decision, phase 03 human gate, 2026-10-18). For the record: the 2025 file is
  "approximately 200 GB", a tar with JSONL, on Academic Torrents and in the requester-pays S3
  bucket `api-snapshots-reqpays-crossref`, with no published checksums
  (https://www.crossref.org/documentation/retrieve-metadata/bulk-downloads/). The bounded REST
  API by DOI is the only Crossref access path.

The sample stores one work `message` object per line, the shape of the REST `message` object.

## Work fields (verified, https://github.com/CrossRef/rest-api-doc/blob/master/api_format.md)

| Field | Type | Use |
|---|---|---|
| `DOI` | String, required | DOI linkage. Case varies between records, so compare in lowercase |
| `title` | Array of String, required | Title (first element) |
| `author[]` | Array of Contributor, optional | Author mentions. Can be absent |
| `author[].family` | String, required in Contributor | |
| `author[].given` | String, optional | |
| `author[].ORCID` | URL-form ORCID, optional | ORCID linkage. Accept both `http://` and `https://` resolver forms (the scheme in practice is unverified) |
| `author[].authenticated-orcid` | Boolean, optional | ORCID provenance strength (match policy: entity-resolution-engineer) |
| `author[].affiliation[].name` | String | **Batch only** (HD-03-02): entity-resolution features; dropped before Neptune, DynamoDB, S3 Vectors, and runtime exports. No resolved institution ID was verified in Crossref affiliations |
| `author[].sequence` | `first` / `additional` | Seen on the live test record. Not in api_format.md |
| `issued` | Partial Date, required: earliest of `published-print` and `published-online`; only year required | Year |
| `container-title` | Array of String | Venue |
| `type` | Type ID from `https://api.crossref.org/v1/types` | Work type |
| `reference[]` | Array of Reference | Citation evidence. Entries may carry `DOI` or only `unstructured` text |
| `abstract` | XML String, optional: "Abstract as a JSON string or a JATS XML snippet encoded into a JSON string" (re-read 2026-11-30) | **Policy: not ingested.** Abstracts "retain the license under which they were published". **Discrepancy:** the current normalizer does read it (see below) |
| `subject` | Array of String, optional: "Subject category names, a controlled vocabulary from Sci-Val. Available for most journal articles" (re-read 2026-11-30) | Subject labels (see below) |
| `ISSN` | Array of String, optional (re-read 2026-11-30; the description cell is empty) | Venue ID (see below). `issn-type` ("List of ISSNs with ISSN type information") is not read |

## Fields the code reads (hadoop normalizer)

Reading code: `modules/hadoop/src/main/scala/edu/uic/cs441/scholarchain/hadoop/SourceNormalizers.scala`
(`crossref`, `CrossrefTypes`), read by dataset-engineer on 2026-11-30. Linkage use: `SourceJobs.scala`
(`ExactIds.keys`, Job 3) and `Blocking.scala` in the same directory. Types are from api_format.md
(https://raw.githubusercontent.com/CrossRef/rest-api-doc/master/api_format.md, re-read 2026-11-30).

| Field | Type | Meaning and how the code uses it | Linkage |
|---|---|---|---|
| `DOI` | String, required | Work ID `work:doi:<doi>`. Missing or invalid gives `missing-key` | **exact key** (`doi`) |
| `type` | String, required (type ID) | Only `journal-article`, `proceedings-article`, `book-chapter`, `book`, `monograph`, `edited-book`, `posted-content`, `report`, `dissertation`, `reference-entry` are normalized. Any other type gives `unsupported-record-type` | no |
| `title[0]` | Array of String, required | First title, markup stripped. None gives `missing-title` | blocking key and match feature |
| `issued.date-parts[0][0]` | Partial Date, required ("Only `year` is required") | Year. `[[null]]` gives no year, not a rejection | match feature (`yearGap`) |
| `ISSN[0]` | Array of String, optional | First ISSN becomes the venue ID in namespace `issn` | match feature (`sameVenue`), not an exact key |
| `subject[]` | Array of String, optional | Each label becomes a hashed `topic:sc1:` topic ID plus a core Topic record (Crossref subjects have no IDs) | no |
| `author[].given`, `author[].family` | String (`family` required in Contributor) | Joined as `given family` into the mention name | blocking key and match feature |
| `author[].name` | String (**not in the api_format.md Contributor table**; unverified) | Fallback mention name when `given` and `family` are both absent. An author with no name is skipped | blocking key and match feature |
| `author[].ORCID` | URL, optional | Normalized ORCID. An invalid value is kept as `MentionExtra.invalidOrcid` | **exact key** (mention scope, `orcid:<iD>`) |
| `author[].affiliation[].name` | String, required in Affiliation | Joined with `; ` into the mention's `affiliationText`. Batch only (HD-03-02) | no |
| `container-title[0]` | Array of String, optional | Venue name (`WorkExtra.venueName`) | no |
| `reference[].DOI` | String in Reference | Cited works as `work:doi:<doi>` (`WorkExtra.referencedWorkIds`) | citation evidence, not an exact key |
| `abstract` | XML String, optional | **Read**: markup stripped into `WorkExtra.abstractText`, which Job 2 writes to its `workextras` output (`SourceJobs.scala`, `emit("workextras", ...)`). This contradicts the policy above and the manifest subset rule ("The abstract field is dropped at ingestion"). No production reader of `workextras` abstracts was found on 2026-11-30. Open question `Q-crossref-abstract-read` | no |

Not read by the current normalizer: `author[].authenticated-orcid`, `author[].sequence`,
`issn-type`, `reference[].unstructured`, and the response envelope (`message-version`). The
committed sample does not carry `subject`, `ISSN`, or `abstract`.

## Human decisions (human decision, phase 03 human gate, 2026-10-18)

- **HD-03-01:** ORCID iDs only as Crossref carries them (`ORCID`, `authenticated-orcid`). No ORCID
  profile data.
- **HD-03-02:** affiliation names are batch only (see the table).
- **HD-03-03:** bounded REST API by DOI only; no bulk data file.
- **HD-03-04:** confirmation download approved in principle, not run: a few hundred DOIs through
  `fetch-by-id.sh crossref` (cap 500) to confirm the ORCID URL scheme, `sequence`, the
  affiliation object shape, and the `[[null]]` date quirk.

## Linkage keys

`DOI` (namespace `doi`), `author[].ORCID` (namespace `orcid`), `reference[].DOI` (namespace `doi`).

## Licensing of fields (verified, https://www.crossref.org/documentation/retrieve-metadata/)

Bibliographic metadata, including references, consists of facts and is not subject to
copyright. Crossref-generated data is CC0. Abstracts are under publisher or author copyright.

## Quirks the sample exercises (`datasets/samples/crossref/crossref-works-sample.jsonl`)

- Mixed-case DOI (`10.5555/SC441.0002`) against lowercase elsewhere.
- An invalid ORCID check digit (`0000-0002-1825-0098`) that must be rejected, not linked.
- A 24-author work, matching the DBLP large-team record.
- A work with no `author` and `issued.date-parts` of `[[null]]` (unverified quirk modeled on
  practice).
- A reference with only `unstructured` text.
- A truncated, malformed final line.
