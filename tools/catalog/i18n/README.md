# Catalog translations

`nb.json` (Norwegian bokmål), `fi.json` (Finnish) and `sv.json` (Swedish) hold the names and series for the catalog,
keyed by mug id. `source` says where a name comes from:

- `official`: the name appears in shop or retailer data for that country (the catalog `aliases` hold Finnish and
  Norwegian shop names; Swedish ones come from Swedish retailers and Moomin Arabia's Swedish names). A `note` says what
  was dropped or added (edition count, size suffix, colour). Check rows with a `note`.
- `translated`: written by hand in natural language. Character names follow the shop spelling of that country.
- `verified`, `verified-medium`: a research pass checked the name against Norwegian retailer and list pages
  (`source_url` has the page, `draft_name` the earlier wording). `verified-medium` rests on list pages that copy each
  other, so a look at a real mug label or the shop title is still worth it.
- `unchanged`: a brand, a letter or a proper name that reads the same. The app shows the English name.

`apply_i18n.py` merges all three files into a built `catalog.json` as `name_<code>` and `series_<code>`:

    python3 -I tools/catalog/i18n/apply_i18n.py catalog.json catalog-i18n.json

It is idempotent. The app reads `name_<code>`, `series_<code>` and `description_<code>` for the codes in
`L10n.supported` and falls back to the English `name`, `series` and `description`.

`name_joints` says where a long word of a name is best broken (`Sail|boat`), for the narrow places of the app.
It comes from a `joints.json` beside these files or from `--joints PATH` (see `apply_i18n.py`). App versions
that do not know the field ignore it. The names themselves stay as they are: a soft hyphen inside a name would
break search and sorting in installed apps.

The YAML pipeline (`muki`) takes the same fields in `mugs/<id>.yaml` (`name_nb`, `name_fi`, `name_sv`) and in
`series.yaml` (`name_nb`, `name_fi`, `name_sv` per series) and ships them as `name_<code>` and `series_<code>`.
