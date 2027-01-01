# Google Play listing drafts

Drafts for the Play Console store listing. The owner reviews every line. Limits: title 30, short description 80,
full description 4000 characters (checked, see the counts at the end).

Rules these drafts follow (`AGENTS.md` and `docs/SPEC.md`, section 4, Fan app safeguards): no Moomin word, no Moomin
logo and no maker name in the title, short description, icon or keywords. The full description carries the fan
notice, which is the one place that names the rights holders (as the About screen does). Whether the full
description may also name Arabia once, factually, is the owner's call (SPEC, open question 4): see "Owner choice" below.

## Fixed fields

| Field | Value |
|---|---|
| Default language | English (United States). Add Norwegian Bokmål (no-NO) as a translation. |
| App name | see each language below |
| App or game | App |
| Category | Lifestyle (alternative: Tools; not Shopping, the app sells nothing). Tags: pick "Lifestyle" related, e.g. "Collecting" if offered. |
| Free or paid | Free. Never switchable to paid later. |
| Contact email | roman@slob.no |
| Contact website | https://github.com/kxzl/mukihylly |
| Contact phone | Leave empty (optional for non-traders). |
| Privacy policy URL | https://github.com/kxzl/mukihylly/blob/main/docs/privacy.md |
| Developer name (account) | A plain name that does not read as a brand or as Moomin/Arabia related. |
| App icon | `docs/play/graphics/icon-512.png` (512 x 512, 32-bit PNG, our mug + m icon; made by `tools/store-art/build.py`). |
| Feature graphic | `docs/play/graphics/feature-1024x500.png` (our pencil harbour scene and icon mug; same script). |

## English (en-US)

**Title** (max 30):

    Mukihylly: Mug Collector

**Short description** (max 80):

    Keep track of the character mugs you own and want. Free, no ads, no account.

**Full description** (max 4000):

    Mukihylly is a free app for people who collect character mugs. Browse a catalog, mark each mug as owned or on your wishlist, and see your whole collection at a glance. There is no limit on how many mugs you can keep.

    WHAT YOU CAN DO
    - Browse the catalog and find a mug by name or year.
    - Open a series and see which of its mugs you still miss.
    - Mark a mug as owned or as a wish. Keep several copies of the same mug.
    - Add a note, the year you got it, and what it is worth to you.
    - Show a mug to the camera: the app shows the three mugs that look most like it, and you pick the right one. It runs on your phone and your photos are not uploaded. The camera needs a one-time download first.
    - Take a photo of your own mug, or choose one from the gallery, and keep it with the entry.
    - See an overview of your collection and the total of the values you typed, in the currency you choose.
    - Save a copy, or let the app put one in a folder you pick (for example in Google Drive), and get your mugs back on a new phone.
    - English, Norwegian, Finnish and Swedish.

    PRIVATE BY DESIGN
    Your mugs, notes and photos are kept on your phone. They leave it only if you save a copy, pick a folder for copies, or have Android backup on. There is no account, no sign-in, no ads and no tracking, and the app has no analytics of its own. It downloads the public catalog, mug pictures, extra scenes and what the camera needs from a static file host, and sends nothing about you or your collection. The Google ML Kit component used for the camera cut-out may send standard diagnostics to Google, with an identifier for the installation; see the privacy policy. The app is free and has no purchases or paid features.

    OPEN SOURCE
    The code is open source under the GPL-3.0 licence: https://github.com/kxzl/mukihylly . Bug reports, catalog corrections and translations are welcome there.

    NOT AN OFFICIAL APP
    Mukihylly is an unofficial fan app for collectors. It is not affiliated with or endorsed by Moomin Characters Oy or Arabia/Fiskars. Moomin is a trademark of Moomin Characters Oy. Mug pictures belong to their owners. If you own a picture and want it removed, open an issue at https://github.com/kxzl/mukihylly/issues and it is taken out of the catalog quickly.

    Made by a small group of fans. No guarantees and no promised uptime. The app was built with the help of AI coding tools, and a human reviews the work.

## Norwegian Bokmål (nb-NO)

**Tittel** (maks 30):

    Mukihylly: Krussamler

**Kort beskrivelse** (maks 80):

    Hold oversikt over krusene du eier og ønsker deg. Gratis, uten reklame og konto.

**Full beskrivelse** (maks 4000):

    Mukihylly er en gratis app for deg som samler på krus med figurer. Bla i katalogen, merk av krusene du har og krusene du ønsker deg, og se hele samlingen på én gang. Det er ingen grense for hvor mange krus du kan legge inn.

    DET KAN DU GJØRE
    - Bla i katalogen og finn et krus på navn eller årstall.
    - Åpne en serie og se hvilke av krusene du mangler.
    - Merk av et krus som ditt, eller sett det på ønskelisten. Ha flere eksemplarer av samme krus.
    - Legg til et notat, året du fikk det og hva det er verdt for deg.
    - Hold et krus foran kameraet. Appen viser de tre krusene som ligner mest, og du velger det rette. Gjenkjenningen skjer på telefonen, og bildene dine lastes ikke opp. Først må kameraet laste ned det det trenger, én gang.
    - Ta bilde av ditt eget krus, eller velg et bilde fra galleriet, og lagre det sammen med kruset.
    - Se en oversikt over samlingen og summen av verdiene du har skrevet inn, i valutaen du velger.
    - Lagre en kopi, eller la appen legge en i en mappe du velger (for eksempel i Google Disk), og hent krusene tilbake på en ny telefon.
    - Norsk, engelsk, finsk og svensk.

    PERSONVERN FRA START
    Krusene, notatene og bildene dine lagres på telefonen. De forlater den bare hvis du lagrer en kopi, velger en mappe for kopier eller har sikkerhetskopiering i Android slått på. Ingen konto, ingen innlogging, ingen reklame og ingen sporing, og appen har ingen egen analyse. Den laster ned den offentlige katalogen, krusbilder, ekstra bakgrunner og det kameraet trenger fra en vanlig filtjener, og sender ingenting om deg eller samlingen din. Google ML Kit, som brukes til å klippe ut kruset på bilder, kan sende vanlig diagnostikk til Google med en ID for installasjonen; se personvernerklæringen. Appen er gratis og har ingen kjøp eller betalte funksjoner.

    ÅPEN KILDEKODE
    Koden er åpen kildekode med GPL-3.0-lisens: https://github.com/kxzl/mukihylly . Feilrapporter, rettelser i katalogen og oversettelser er velkomne der.

    IKKE EN OFFISIELL APP
    Mukihylly er en uoffisiell fanapp for samlere. Den har ingen tilknytning til Moomin Characters Oy eller Arabia/Fiskars, og er ikke godkjent av dem. Moomin er et varemerke som tilhører Moomin Characters Oy. Bildene av krusene tilhører dem som eier dem. Eier du et bilde og vil ha det fjernet, åpne en sak på https://github.com/kxzl/mukihylly/issues, så blir det raskt tatt ut av katalogen.

    Laget av en liten gruppe fans. Ingen garantier og ingen lovet oppetid. Appen er laget med hjelp av AI-verktøy for koding, og et menneske går gjennom arbeidet.

## Owner choice: naming Arabia in the description

The drafts name Moomin Characters Oy and Arabia/Fiskars only in the "not an official app" paragraph, as a
disclaimer. That matches the About screen. Options:

1. Keep as drafted (recommended). Pro: honest, mirrors About, no keyword use. Con: the store search will not match
   "Arabia" or "Moomin" well, so people find the app by "mug collector" only.
2. Add one factual sentence to the first paragraph: "It covers mugs made by Arabia." Pro: better discovery. Con: more
   brand exposure in a listing that Google's impersonation policy reviews; do not repeat it and never put it in the
   title or short description.
3. Drop the rights-holder names from the listing and keep only "unofficial fan app, not affiliated with any maker".
   Pro: the least exposure. Con: the notice is less clear, and the About screen still names them.

## Risks with Google Play's policies on fan apps and trademarks

Checked 2026-12-20 against Google's Impersonation and Intellectual Property policies
(https://support.google.com/googleplay/android-developer/answer/9888072).

1. **Third-party art in screenshots and in the app.** Google requires that all content in the app and the listing is
   the developer's own or licensed. The catalog pictures are real mug photos with Moomin art, downloaded after
   install (AGENTS.md, third carve-out; the owner accepts the takedown risk). Do NOT use those pictures in
   screenshots, the feature graphic or the icon. Take store screenshots from the bundled sample catalog
   (`assets/catalog/sample.json`, invented names, no pictures) or with the picture pack removed. A reviewer who
   installs the app and downloads the pack still sees the pictures, so a rejection or a later takedown remains
   possible. If it happens: follow `docs/SPEC.md`, "Removing a picture", or turn pictures off for everyone with
   `images_enabled: false` in the manifest (`tools/publish/README.md`) and appeal.
2. **Trademark in the listing.** Google rejects brand names in the title, icon and developer name that imply an
   affiliation, even for non-profit fan apps, and treats a fan app as a violation unless the rights holder agrees.
   Mitigation: no Moomin word and no logo in title, icon, short description, screenshots and developer name; a clear
   disclaimer; no keyword stuffing (do not list the names as tags). Google states that if you hold written permission
   you should contact the Play team before submission. The owner decided not to ask Moomin Characters for permission
   (SPEC, Support); that choice carries the main risk of a trademark complaint to Google.
3. **A rights-holder complaint** goes through Google's trademark form and can suspend the app, and repeated
   violations can affect the developer account. The account's other apps and the closed-testing clock would be at
   risk. Keep the removal path fast and keep a reply ready.
4. **Mug names.** The catalog uses real mug names (some contain character names). They are product data and appear
   only after the catalog download, never in the listing text. Keep them out of the listing and out of screenshots.
5. **Closed testing is reviewed too.** Google reviews new apps before even a closed track goes live, so the first
   review is the first real test of points 1 to 3.

## Screenshots

`tools/store-art/screenshots.sh` writes eight 1080 x 1920 JPEG pictures in English and in Norwegian to
`preview-shots/store/`: My mugs, the camera's three suggestions, a mug page, a series, Missing, Find a mug,
Overview, and Keep my mugs safe. All mug names and mug pictures in them are invented (see risk 1). **Run it on the final
look, just before the upload**, and look at each picture. Google takes 2 to 8 phone screenshots, JPEG or PNG without
alpha, 320 to 3840 px a side, and the long side at most twice the short one. Upload the English set to the default
listing and the Norwegian set to no-NO. Tick the AI-generated box on an asset if Play asks and it applies
(`console-forms.md`, "Store assets made with AI").

## Character counts

Checked 2027-01-01 (limits 30 / 80 / 4000): English title 24, short 76, full 2397. Norwegian title 21, short 80, full 2513.
Recount after any edit.
