# Catalog translations

`nb.json` holds the Norwegian (bokmål) names and series for the catalog, keyed by mug id.
`source` says where a name comes from:

- `official`: the name appears in Norwegian shop or retailer data (Moomin Arabia Norway, Christiania Glasmagasin,
  Finn.no listings). Check rows with a `note`.
- `translated`: written by hand in natural bokmål. Character names follow the Norwegian shop spelling.
- `unchanged`: a brand, a letter or a proper name that reads the same in Norwegian. The app shows the English name.

`apply_nb.py` merges `nb.json` into a built `catalog.json` as `name_nb` and `series_nb`. The app reads
`name_<code>`, `series_<code>` and `description_<code>` for the codes in `L10n.supported`, and falls back to the
English `name`, `series` and `description`.
