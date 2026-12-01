# arXiv metadata (OAI-PMH): schema note (source_type `arxiv`)

Owner: dataset-engineer. Verified 2026-10-18 unless marked unverified.

Schema version: OAI-PMH `protocolVersion` 2.0 (Identify, retrieved 2026-10-18) with
`metadataPrefix=arXiv`, namespace `http://arxiv.org/OAI/arXiv/`, schema
https://oaipmh.arxiv.org/OAI/arXiv.xsd. The XSD has no `version` attribute and states no version
number. Its latest revision note is dated 2014-06-24 (read 2026-11-30). So: no published schema
version; pinned by that XSD as retrieved on 2026-10-18 and by each harvest's `responseDate`.

## Access (verified)

- OAI-PMH 2.0 base URL `https://oaipmh.arxiv.org/oai` (it replaced `export.arxiv.org/oai2` in March
  2025). Identify reports `earliestDatestamp` 2005-09-16, `deletedRecord` persistent, and
  granularity `YYYY-MM-DD` (https://oaipmh.arxiv.org/oai?verb=Identify).
- Formats (`ListMetadataFormats`): `oai_dc`, `arXiv` (https://oaipmh.arxiv.org/OAI/arXiv.xsd,
  namespace `http://arxiv.org/OAI/arXiv/`), `arXivOld`, and `arXivRaw`. ScholarChain uses `arXiv`,
  which separates author name parts.
- Terms of Use: "no more than one request every three seconds" over a single connection, for all
  of a user's machines together. Do not store or serve e-prints (PDF or source) unless the license
  allows it. **ScholarChain harvests metadata only.**
  (https://info.arxiv.org/help/api/tou.html)
- Full harvests: make requests without a datestamp range. Incremental harvests: set `from` to
  the last response date and leave `until` unset. Resumption tokens expire daily
  (https://info.arxiv.org/help/oa/index.html).

## `arXiv` metadata elements (verified, arXiv.xsd)

Required `id`. Optional `created updated authors title msc-class acm-class report-no journal-ref
comments abstract categories doi proxy license`. `authors` holds one or more `author`, each with
a required `keyname` and optional `forenames`, `suffix`, and repeatable `affiliation`.

| Field | Use |
|---|---|
| `id` | arXiv ID, namespace `arxiv`. New style `YYMM.NNNNN`, old style `archive/YYMMNNN` |
| `authors/author` (ordered) | Author mentions with position. `keyname` = family name |
| `title` | Title. Can contain line breaks and indentation, so collapse whitespace |
| `doi` | DOI of the published version, when the submitter supplied one |
| `categories` | Space-separated subject classes |
| `license` | License URL of the **e-print**. Metadata itself is CC0 |
| `created`, `updated` | Version dates |
| `abstract` | CC0 as metadata. Used only as embedding text if rag-engineer chooses to |
| header `@status="deleted"` | Deleted record. No metadata element (OAI-PMH) |

Unverified: the OAI identifier prefix `oai:arXiv.org:` used in the sample headers, because the
Identify response carried no oai-identifier description. Also unverified: whether author names
can contain TeX accent escapes such as `M\"uller`. The sample includes one so that the parser
decides on a policy explicitly.

## Fields the code reads (hadoop normalizer)

Reading code: `modules/hadoop/src/main/scala/edu/uic/cs441/scholarchain/hadoop/SourceNormalizers.scala`
(`readArxiv`, `arxiv`, `deLatex`), read by dataset-engineer on 2026-11-30. Linkage use:
`SourceJobs.scala` (`ExactIds.keys`, Job 3) and `Blocking.scala` in the same directory. The reader
is not namespace-aware and matches element names by path. Every text value is trimmed and its
whitespace collapsed.

| Element | Type as read | Meaning and how the code uses it | Linkage |
|---|---|---|---|
| `header/@status` | attribute | `deleted` gives the rejection `deleted-record` | no |
| `header/identifier` | string | Fallback work ID when `metadata/arXiv/id` is absent, after stripping the (unverified) `oai:arXiv.org:` prefix | **exact key** (`arxiv`) when used |
| `metadata/arXiv/id` | string, required by the XSD | Work ID `work:arxiv:<id>`. Missing or invalid gives `missing-key` | **exact key** (`arxiv`) |
| `title` | string | Title. Missing gives `missing-title` | blocking key and match feature |
| `created` | string date | Year = its first four characters (a version date, not necessarily the publication year) | match feature (`yearGap`) |
| `doi` | string | DOI of the published version | **exact key** (`doi`) |
| `categories` | space-separated string | Each category becomes a hashed `topic:sc1:` topic ID plus a core Topic record | no |
| `abstract` | string | `WorkExtra.abstractText` (CC0 metadata) | no |
| `authors/author/forenames`, `keyname`, `suffix` | string | Joined in that order, then `deLatex` drops TeX accent commands (`M\"uller` becomes `Muller`, not `Müller`). Document order is the author position | blocking key and match feature |
| `authors/author/affiliation` (repeatable) | string | Joined with `; ` into the mention's `affiliationText`. Batch only (HD-03-02) | no |

The record type is always `preprint`, and no venue is set. Other `metadata/arXiv` children
(`updated`, `license`, `comments`, `journal-ref`, `msc-class`, `acm-class`, `report-no`, `proxy`)
are captured but not used.

## Linkage keys

arXiv ID (namespace `arxiv`; to DBLP CoRR `ee` URLs and keys), and DOI (namespace `doi`; to DBLP
`ee`, Crossref, OpenAlex). No ORCID in the `arXiv` format.

## Human decisions (human decision, phase 03 human gate, 2026-10-18)

- **HD-03-02:** `authors/author/affiliation` strings are batch only, for example as
  entity-resolution features, and are dropped before Neptune, DynamoDB, S3 Vectors, and any
  runtime-facing export. arXiv has no resolved institution IDs.
- **HD-03-04:** confirmation download approved in principle, not run: one ListRecords page
  (`fetch-by-id.sh arxiv --max-pages 1`) to confirm the OAI identifier prefix and TeX escapes.

## Quirks the sample exercises (`datasets/samples/arxiv/arxiv-oai-sample.xml`)

- A TeX-escaped name (`M\"uller`) where other sources have `Müller`.
- A multi-line title.
- An old-style ID with `suffix` and no DOI or license.
- A deleted record with a header only.
- The same work as the DBLP CoRR record and the conference DOI.
