# How to photograph a mug for the catalog

You do not need a good camera, only a window and a sheet of paper. A phone is fine. This page tells you how to shoot
a mug so the app can cut it out and show it next to the others, and what happens after you send it.

[Send a photo](https://github.com/kxzl/mukihylly/issues/new?template=mug-photo.yml) when you have one.

## Why we ask

The catalog pictures come from shops and collector sites. A shop can take its pictures down at any time. A good
photo from a collector is a safety net: if a picture disappears, yours can stand in, with your name on it. A better
photo may also replace a weak one, after the maintainer has looked at both.

## The shot

1. **Daylight.** Stand by a window, out of direct sun. Switch the flash off. Soft light from the side or the front
   is best; no lamp that colours the light yellow.
2. **A plain background.** White or light grey paper or card, curved up behind the mug so there is no edge or fold
   in the picture. A white wall, a sheet or a white shelf board also works. No pattern, no wood, no cloth with creases.
3. **Straight on, the side with the print.** Put the mug on its foot, the print turned straight to the camera. The
   handle may be on either side. Hold the phone level, at the height of the middle of the mug, and do not tilt it.
4. **The whole mug, with air round it.** The rim, the foot and the handle must all be in the picture, with some empty
   background on every side. Do not crop tight. One mug, alone: no second mug, spoon, saucer, tea bag or ribbon.
5. **Step back and zoom a little.** Two metres away and a 2x zoom looks truer than a close-up, which bends the
   mug. A pile of books or a small tripod keeps the phone still.
6. **Clean and clear.** Wipe the mug, and check the print is sharp (tap the screen to focus on it). If a window or
   a lamp shows in the glaze, turn the mug a little or move to another spot.
7. **No watermark, no text, no filter, no editing.** Send the photo as the camera made it. Do not add a frame or a
   logo, and do not remove the background yourself. We do that.

## What we check

Every photo goes through a tool and then through the maintainer. The tool checks:

| Check | What it wants |
|---|---|
| Size | At least 1500 px on the short side |
| Background | A plain, light, nearly colourless background all round the edge |
| Mug only | One mug, whole, not cut off by the frame, nothing joined to it |
| Looks like the mug | It matches the catalog picture of the mug you named |
| New | It is not a copy of a photo we already have |

The maintainer then looks for what a tool cannot see: watermarks, text, retouching, and whether the picture is a
good one. Nothing is added to the app before that. If your photo is not used, we tell you why in the issue.

## Your rights and your name

- You must have taken the photo yourself.
- You license it under [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/) (CC BY 4.0):
  anyone may use it, also in other places, if they credit you. The licence covers your photo as a photo. It does not
  change who owns the mug's design or the Moomin artwork on it.
- You choose the credit name or nick. Use a nick if you prefer. Your credit appears in these places, and sending the
  photo means you accept them as your attribution under CC BY 4.0:
  - the photographers list in the README on GitHub;
  - the catalog data, as a credit field next to the picture (public, anyone can read it);
  - from a coming app version, as "Photo: name" on the mug page and on the Thanks page. Photos may go live before that
    version is out, and until then the app itself does not show your name.
- Do not send a photo with a person's face in it, or anything private in the background.
- You can ask us to remove your photo at any time, in the issue or by opening a new one. We remove it from the next
  catalog, drop your name from the lists, and delete our copy. Phones pick up the change on their next catalog check.
  Copies that other people have already taken under the licence are theirs, and we cannot call those back.
- If the owner of the Moomin artwork asks for a mug to be removed, every picture of that mug goes, including yours.
  Your photo shows the artwork, so the licence of the photo cannot protect it.
- The replies in your issue (thanks, approved, what to fix) come from a bot account that belongs to the project, not
  from a person's own account. A person still looks at every photo.

## Hints for the sharp-eyed

- Photos from a phone are often HEIC (iPhone) or very large. JPG and PNG under 10 MB work in the form. On an iPhone,
  choose Most Compatible in Settings, Camera, Formats, or share the photo as JPG.
- Switch off location tagging for the camera if you do not want the place of your shelf in the file.
- Mini mugs with a ribbon through the handle are hard to cut out. Take the photo anyway, but pull the ribbon to the
  back or take it off if you can.
- Mugs with a glossy white glaze on a white background can be hard for the cut-out. A light grey background
  (a sheet of grey card) gives the glaze an edge to stop at.

## For people who like to check first

If you have the repository, you can run the checks yourself before you send the photo:

    cd tools/photos
    uv run --python 3.12 --extra check python -I check_contribution.py PHOTO.jpg MUG_ID \
        --recognition-dir DIR_WITH_catalog.vec_AND_model.tflite

Without `--recognition-dir` it still checks size, background and mug only, and says it skipped the rest. The
catalog vectors and the model are not in the repository (`tools/recognition/README.md`), so most people will skip
this and let the maintainer's tool run it.
