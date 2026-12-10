# learnharness-ios

A thin iPhone app for a self-hosted [LearnHarness](https://github.com/amosblomqvist/learnharness) server. It shows the server's web page full screen in a web view. The UI, the lessons and the teacher all run on the server, so a LearnHarness update on the server needs no app update.

The app has no LearnHarness code in it.

## What the app adds over a home screen web clip

- Phone layout: LearnHarness has none, and its sidebar takes most of a phone's width. On every page the app loads `/lh-mobile.js` from the server, if the server has one. The file keeps the sidebar closed on load, makes it slide over the page and closes it after you pick a session. A long press opens the session menu (Rename, Export, Delete), which upstream opens only on a right-click. The file lives on the server, so a fix needs no new IPA.

- Dictation: the microphone is granted to the server's own pages without asking each time.
- Downloads, such as "Export as Markdown", open the share sheet.
- Links to other sites open in Safari. Pages the server opens in a new window open in a sheet with a Done button.
- The status bar and the home indicator strip take the page's background color.
- When the server can't be reached, an error screen offers Try again and Change server. The app also retries when it comes back to the foreground.

## Server address

On first launch the app asks for the server address, for example `https://macbook.your-tailnet.ts.net`. A missing `https://` is added. To change it later, press and hold with two fingers anywhere in the app, or edit it in the Settings app under LearnHarness.

Dictation needs an HTTPS address. Over plain HTTP, WebKit doesn't offer the microphone to the page.

## Install

Add this SideStore source:

```
https://raw.githubusercontent.com/Tobiazi/learnharness-releases/main/source.json
```

## Build and publish

GitHub Actions builds an unsigned IPA on macOS and SideStore signs it on the phone. Push a tag such as `v0.1.0`, or run the "LearnHarness iOS" workflow by hand with publish turned off for a build check. `app/scripts/publish.sh` copies the IPA to [learnharness-releases](https://github.com/Tobiazi/learnharness-releases) and updates its `source.json`, keeping the newest 3 versions. It needs the `RELEASES_DEPLOY_KEY` secret, a write deploy key of that repo.

The icon is drawn by `tools/make_icon.py`.
