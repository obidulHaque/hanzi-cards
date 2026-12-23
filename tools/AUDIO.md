# Mandarin pronunciation

The app plays local MP3 files from `web/audio`. Each card has a word and a complete example sentence. The four-digit ID in each filename corresponds to the ID in `web/cards.js`. For example, card 42 uses `0042-word.mp3` and `0042-sentence.mp3`. Both buttons use the same recording. Slow playback preserves pitch at 0.75×.

## Regenerate the audio

Install Python 3.12 and run the following from the source folder. The Python environment and downloaded voice resources are build-time dependencies. The app itself needs only the finished MP3 files.

```sh
python3.12 -m venv build/audio-env
build/audio-env/bin/python -m pip install onnxruntime==1.32.0 numpy==2.5.5 lameenc==1.9.0 pypinyin==0.55.0 soundfile==0.14.0
build/audio-env/bin/python tools/generate_audio.py --model-dir build/mandarin-model --kind word --ids 42
python3 tools/generate_google_sentence_audio.py --ids 42
```

On Windows, run the equivalent commands in PowerShell.

```powershell
py -3.12 -m venv build/audio-env
.\build\audio-env\Scripts\python.exe -m pip install onnxruntime==1.32.0 numpy==2.5.5 lameenc==1.9.0 pypinyin==0.55.0 soundfile==0.14.0
.\build\audio-env\Scripts\python.exe tools/generate_audio.py --model-dir build/mandarin-model --kind word --ids 42
python tools\generate_google_sentence_audio.py --ids 42
```

Omit `--ids 42` to rebuild all clips covered by that command. The native/MeloTTS generator covers levels 1–3. Pass `--kind word` to rebuild headwords. Sentence clips are downloaded with `generate_google_sentence_audio.py` from the Chinese sentence text. Add `--skip-existing` to resume an interrupted download. For a changed card, supply its ID and omit `--skip-existing` so its new clips replace the old ones. Adjust `--jobs 2` for the number of local voice instances, or use `--jobs 4` for Google sentence downloads. Downloads are required on the first build. The word generator checks its cached source assets before use.

## Native recordings

The deck uses individually matched recordings by Yue Tan, Chen Wang, Wei Gao, Congcong, CanonNi and speakers from AISHELL-3. Most come from the Audio-cmn word and tone-syllable collections. Additional recordings come from the Shtooka Project, Lingua Libre and AISHELL-3. The file `human_words.json` identifies the source path and SHA-256 for each matched headword. The generator checks the current word and displayed pinyin before choosing a recording. Changed or unmatched headwords use the pinyin-controlled MeloTTS synthesizer. Sentence clips use the Google voice described below. Recordings are level-matched, trimmed at the edges and encoded as MP3. [Source collection](https://github.com/hugolpz/audio-cmn/tree/f759a0f18f27690742957619e1248ed91e9b3f2c) · [Per-recording attribution and licenses](../web/audio-credits.txt)

Use `--recording-cache PATH` to keep the downloaded source recordings in a separate directory. The default cache is `recordings/` inside `--model-dir`. The model and recording cache can be removed after building the app.

## Sentence synthesis and pronunciation

Example sentences use Google Translate's zh-CN Mandarin voice. The build sends the
Chinese sentence from `web/cards.js` directly to the voice, which avoids errors
introduced by converting displayed pinyin into phonemes. The response is saved
as a mono MP3 in `web/audio` by `generate_google_sentence_audio.py`. The script
uses the Google Translate web TTS endpoint without storing account credentials.


## HSK 4 audio

The HSK 4 headwords and examples both use Google Translate’s zh-CN voice. To rebuild them, run the following in a Python environment from the repository root.

```sh
python -m pip install praat-parselmouth==0.4.7 soundfile==0.14.0
python tools/generate_google_sentence_audio.py --level 4 --kind both
```

Use `--kind word` for headwords or `--kind sentence` for examples. The default is sentence. Add `--ids` followed by card numbers to select a smaller batch. Both playback speeds use the same bundled MP3.

For ambiguous isolated characters the generator supplies a homophone with the card’s target reading. The word clip for 着 *zháo* uses the first syllable of Google’s 着火. On the 嗯 *ǹg* card, Praat adjusts the opening syllable to a falling pitch in both clips. The three original Google recordings used for these edits are bundled in `tools/google-recordings/` so replaying the edits uses identical source audio.
