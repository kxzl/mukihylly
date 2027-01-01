# Publishing a new version

One command sends a version to the closed test on Google Play. When you have tried it on your phone, the same command
with `--github` puts it on [GitHub Releases](https://github.com/kxzl/mukihylly/releases), for phones without Google
Play. It never touches production.

**The file that signs the app, `android/key.properties`, is in the worktree
`~/git/mukihylly/.claude/worktrees/release`, and only there. That worktree must stay: never remove it or clean it up.**
It holds the password of the upload key, so keep that password in your password manager too. All commands here run in
that worktree.

## Every time

1. In a pull request: raise the version in `pubspec.yaml`, both parts (`0.2.0+2025` becomes `0.2.1+2026`), and write
   what is new in `tools/release/notes/0.2.1.txt`, in English and Norwegian, at most 500 characters each. Copy the form
   of the file before it, one point per line. People read these notes: Google Play gets them, the app shows them under
   About, What's new, and they make `CHANGELOG.md`. You can add `<fi-FI>` and `<sv-SE>` blocks for the app; without
   them it shows English there, and Google Play does not get them. Then make the change log, and commit it too (a test
   fails if you forget):

       python3 tools/release/changelog.py
2. When it is merged and the checks on main are green, look at what will happen. Nothing is sent:

       cd ~/git/mukihylly/.claude/worktrees/release && git fetch origin && git checkout --detach origin/main && tools/release/publish.py --dry-run

3. Send it to Google Play:

       tools/release/publish.py

4. It stops there and shows a line with `adb install -r`. Connect your phone and run that line. It installs the very file
   that will go on GitHub, over the app you have, and your mugs stay. (Or update from the test on Google Play, when it
   is there.) Look at My mugs, one mug and the camera. No check has run this file before you.
5. Is it good? Then put it on GitHub, where everyone can get it:

       tools/release/publish.py --github

It ends with `Published:` and the link. Testers get the version when Google is done with its review, which can take from
hours to some days.

If it stops, it says `STOPPED:` and why. Run **the same command** again, without step 2. It goes on where it was, also
when main has moved on. One exception: if it stopped before the build was done and main has moved on, start again at
step 2. Only one run can go at a time.

| It says | Do this |
|---|---|
| Google has not made the APK yet | Run it again in an hour. |
| changes are in review | Wait. Or run `tools/release/publish.py --cancel-review`, but know what it does: it takes **every** change of the app that is in review out of review and sends all of them again, also store texts, pictures and forms. |
| `iam.serviceAccounts.getAccessToken` denied | Wait some minutes, a new robot is slow to work. Still so? Do step 4 under "Once" again. |
| not on the track 'alpha' | The closed test has changed in the Play Console. Look there before you publish. |
| has not built version code | Build with the tool first: `publish.py`, or `publish.py --build-only` for an upload by hand. |
| changed during the build | Somebody else used this worktree. Start again at step 2. |
| checks have not run, or are still running | Look at https://github.com/kxzl/mukihylly/actions and wait until the newest main is green. |
| installer check | Step 1 under "Once" was not done before the upload. Do it, raise the version, publish again. |
| The caller does not have permission | Step 5 under "Once". A new permission can take some hours to work. |
| cannot be sent for review automatically | Google refused an earlier change. Open the Play Console, it says what to fix. |

## What the command does

It stops unless the checkout is clean and is the newest main, GitHub's main is the same commit, the workflow
`.github/workflows/check.yml` has passed on main for exactly that commit, and the version is new. What CodeQL finds is
shown, but does not stop it. Before it builds, it checks that all tools are there, that Google lets it in, and that the
newest version on Google Play is on the closed track. It builds the bundle (`tools/release/build_aab.sh`, without the
settings of your terminal), looks at Google Play once more, uploads the bundle to the closed track `alpha`, and fetches
the APK that Google makes from it. It checks that the APK is the right version, has Google's signature and has no
installer check. With `--github` it makes the release with that same APK and its SHA-256.

The APK has the same signature as the app on Google Play, so people can switch between the two and keep their mugs.
Never put an APK there that was built on the Mac: it has another signature, and people would have to remove the app, and
lose what is in it, to change.

Tests, with a fake Google and a fake GitHub: `python3 -m unittest discover -s tools/release`

## Once

1. **Turn the installer check off.** Open https://play.google.com/console/ , choose Mukihylly, then **Protected with
   Play** in the left menu, and find **Automatic protection**. Right: it is off (**Installer check: off**). If it is on:
   **Manage**, turn it off, save. With it on, the APK outside Google Play only says "Get this app from Play". Keep
   Play App Signing on. A change works for the next upload, not for versions that are already there.
2. Install Google's command line tool and sign in with the Google account that owns the app. A browser opens:

       brew install --cask gcloud-cli
       gcloud auth login

3. Open https://console.cloud.google.com/ once and accept the terms if it asks. No payment card is needed.
4. Make the project and the robot account:

       tools/release/make_robot.sh

   It is safe to run again. **On a second Mac** do steps 2 and 4: it finds the robot that is there and uses it, and
   step 5 is not needed. A second Mac also needs `android/key.properties` and the upload key.
5. Open https://play.google.com/console/developers/users-and-permissions , press **Invite new users** and paste the
   address from step 4. Under **App permissions** add Mukihylly only, and tick these two: **View app information
   (read-only)** and **Release apps to testing tracks**. Leave **Account permissions** empty. Press **Invite user**.
   Right: the robot is in the list with access to 1 app, and nothing about production. `publish.py --dry-run` then ends
   with what Google Play has.
6. The first time, publish with `tools/release/publish.py --draft`. It only makes a draft that nobody gets. Look at it
   under **Test and release > Testing > Closed testing**. If it looks right, run the command again without `--draft`.

There is no key file for Google on the Mac. The command asks for a pass that lasts 15 minutes, through your sign-in.
To shut the robot out: remove it in Users and permissions. To sign the Mac out: `gcloud auth revoke`.

In `~/.config/mukihylly-release/`: the upload key, the robot's address, and `releases/`, which remembers which
commit each version was built from.

## Without the setup: upload by hand

Until the steps under "Once" are done, the bundle can go to Google Play by hand, and the command makes only the GitHub
release. It does not talk to Google then. Step 1 under "Once" (installer check off) must be done before the upload.

1. Do step 1 under "Every time", wait for green checks, then build. It must be built with the tool, which remembers the
   code that is in the file:

       cd ~/git/mukihylly/.claude/worktrees/release && git fetch origin && git checkout --detach origin/main && tools/release/publish.py --build-only

   Leave this worktree on that commit until step 5 is done.
2. Upload the file it names in the Play Console (`docs/play/closed-testing.md`, steps 11 to 14) and send it out.
3. The first time only: in the Play Console open **Protected with Play**, find **Play app signing**, and copy the SHA-256
   fingerprint of the **app signing key certificate** (not of the upload key). It is not secret. Then run:

       (umask 077 && pbpaste > ~/.config/mukihylly-release/play-certificate)

4. In the Play Console open **Test and release > Latest releases and bundles**, the new version, tab **Downloads**, and
   download **Signed, universal APK**.
5. Check the file and try it on your phone, then publish. Put in the name of the downloaded file:

       tools/release/publish.py --apk ~/Downloads/FILE.apk --dry-run
       (run the "adb install" line that it shows)
       tools/release/publish.py --apk ~/Downloads/FILE.apk

The file gets the same checks as in the automatic way: version, Google's signature and no installer check. This does not
work for 0.2.0 (2025), which was not built with the tool.

## Undo

**Google Play:** open https://play.google.com/console/ , Mukihylly, **Test and release > Testing > Closed testing**, the
track, tab **Releases**, then **Manage rollout > Halt rollout**. New testers then get the version before it. Phones
that have the new one keep it, because Android does not install an older version over a newer one. Repair it with a new
version that has a higher number.
([Google's page](https://support.google.com/googleplay/android-developer/answer/16285429))

**GitHub:** hide the release (people cannot see or download it, and you can bring it back):

    gh release edit v0.2.1 -R kxzl/mukihylly --draft=true

Or remove it and its tag for good:

    gh release delete v0.2.1 -R kxzl/mukihylly --cleanup-tag

People who have the file keep it. Use a new version number next time, not the same one again.
