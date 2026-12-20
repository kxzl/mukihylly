# sponsors: the names for the "Thank you, sponsors" page

`fetch_sponsors.py` (Python 3.12, standard library only) writes `sponsors.json` and fills the README section.

    python3 -I fetch_sponsors.py --out $SRC/sponsors.json                       # public GitHub sponsors of kxzl
    python3 -I fetch_sponsors.py --out $SRC/sponsors.json --manual names.txt    # plus one-time supporters elsewhere
    python3 -I fetch_sponsors.py --out $SRC/sponsors.json --readme ../../README.md
    python3 -I fetch_sponsors.py --input $SRC/sponsors.json --readme ../../README.md   # no GitHub call

It asks GitHub through the logged-in `gh` (`gh auth status`); the token is never read or printed, and no extra
token scope is needed. `includePrivate: false` is in the query, so private sponsors are not listed and not
counted. Until the Sponsors profile is live the list is empty and the script says so. `names.txt` holds one name per
line, `#` starts a comment.

Then publish (`tools/publish/README.md`): the file travels as the `sponsors` entry of `manifest.json`, and the app
shows it on About, "Thank you, sponsors". Commit the README change. `sponsors.json` itself is not committed.

## Tests

    cd tools/sponsors && uv run --no-project --with pytest python -I -m pytest
