# Hanzi Cards

A floating Chinese flashcard app for Bengali speakers. Study 1,000 HSK words with pinyin, Bengali meanings, example sentences, and offline Mandarin pronunciation. The app remembers your last card.

## Download

| Platform | Download | How to open |
| --- | --- | --- |
| macOS 12 or later · Intel and Apple Silicon | **[Download for Mac (.zip)](https://raw.githubusercontent.com/obidulHaque/hanzi-cards/main/downloads/Hanzi-Cards-Mac.zip)** | Unzip, drag **Hanzi Cards.app** into **Applications**, and open it. |
| Windows 10 or 11 | **[Download for Windows (.zip)](https://raw.githubusercontent.com/obidulHaque/hanzi-cards/main/downloads/Hanzi-Cards-Windows.zip)** | Choose **Extract All**, open the extracted folder, and double-click **Hanzi Cards.exe**. Keep the folder together. |

Both downloads include the complete deck. The Windows app uses .NET Framework 4.8 or later and Microsoft Edge WebView2 Runtime. The included **Read Me.txt** has the setup links.

## Study

![Compact study window with the word, pinyin, Bengali meaning, example sentence and listening controls.](docs/study-view.png)

Click **তালিকা** to browse the deck or filter by HSK level. Press **⌘K** on Mac or **Ctrl+K** on Windows to focus the search. Search by Chinese word, pinyin, Bengali meaning, or card number. Pick a result to jump to that card. Use **←** and **→** to move between cards.

Each word and example sentence has two listening buttons. Press the **speaker (1×)** to hear Mandarin at normal speed, or the **turtle (¾×)** to hear the same voice slowly with its pitch preserved. Click the playing button to stop. All 2,000 clips are included for offline listening. You can hear native Mandarin speakers on 956 headwords and on the example sentences for cards 71 and 210. The remaining clips use a synthesized Mandarin voice that follows the card’s pinyin. [Recording credits and licenses](web/audio-credits.txt)

Drag the **bottom-right grip** to resize the floating card, or drag any window edge. Drag the title bar to move it. The app remembers the size, position, and selected card when you close it. The red button closes, yellow minimizes, and green switches between the corner window and full screen.

## Modify the app

Open this folder in your code editor. To preview a change to the cards or interface, open **web/index.html** in a browser and refresh after saving. Build the desktop app to try changes to the native window or saved progress.

| What you want to change | File |
| --- | --- |
| Chinese words, pinyin, Bengali meanings, example sentences | [web/cards.js](web/cards.js) |
| Colors, fonts, spacing, compact and full-screen layouts | [web/style.css](web/style.css) |
| Scrollbar appearance and dragging | [web/style.css](web/style.css) and [web/scrollbar.js](web/scrollbar.js) |
| Button text and the structure of the card | [web/index.html](web/index.html) |
| Next, previous, keyboard navigation, and card display | [web/cards-ui.js](web/cards-ui.js) |
| Listening buttons, playback speed, and bundled pronunciation | [web/pronunciation.js](web/pronunciation.js) and [audio generation instructions](tools/AUDIO.md) |
| Sidebar, search, and HSK filters | [web/sidebar.js](web/sidebar.js) and [web/library.css](web/library.css) |
| App icon artwork for both platforms | [tools/make_icon.py](tools/make_icon.py) |
| Mac window behavior and traffic-light controls | [macos/HanziCards.m](macos/HanziCards.m) and [macos/TitleBar.m](macos/TitleBar.m) |
| Mac corner resize grip | [macos/ResizeGrip.m](macos/ResizeGrip.m) |
| Windows window behavior and traffic-light controls | [windows/HanziCards.cs](windows/HanziCards.cs) and [windows/Window.xaml](windows/Window.xaml) |

For example, to correct a translation, find the card's `id` in `web/cards.js` and edit its `meaning`. Both desktop builds use this file. Keep the card order when editing translations so saved positions still refer to the same words.

After changing the Chinese text or its pronunciation, regenerate that card’s audio before rebuilding the apps. [Audio generation instructions](tools/AUDIO.md)

## Build from source

Run these commands from the repository root.

**On a Mac**, install Xcode Command Line Tools or Xcode. Quit any open copy of Hanzi Cards, then run:

```sh
./macos/build.sh
open "build/macos/Hanzi Cards.app"
```

**On Windows**, install the .NET 8 SDK or later. The first build restores dependencies from NuGet.

```powershell
dotnet build windows/HanziCards.csproj -c Release
& ".\windows\bin\Release\net48\Hanzi Cards.exe"
```

## Update the downloads

After editing, rebuild the app for each platform you want to distribute. Zip the Mac app bundle or the entire Windows Release output folder, then replace the corresponding ZIP in `downloads/` using its existing filename. Commit and push both the source edits and the updated ZIP. The README download links will point to the new builds.
