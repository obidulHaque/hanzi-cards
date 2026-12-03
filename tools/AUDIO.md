# Mandarin pronunciation

The app plays local MP3 files from `web/audio`. Each card has a word and a complete example sentence. The four-digit ID in each filename corresponds to the ID in `web/cards.js`. For example, card 42 uses `0042-word.mp3` and `0042-sentence.mp3`. Both buttons use the same recording. Slow playback preserves pitch at 0.75×.

## Regenerate the audio

Install Python 3.12 and run the following from the source folder. The Python environment and downloaded voice resources are build-time dependencies. The app itself needs only the finished MP3 files.

```sh
python3.12 -m venv build/audio-env
build/audio-env/bin/python -m pip install onnxruntime==1.32.0 numpy==2.5.5 lameenc==1.9.0 pypinyin==0.55.0 soundfile==0.14.0
build/audio-env/bin/python tools/generate_audio.py --model-dir build/mandarin-model --ids 42
```

On Windows, run the equivalent commands in PowerShell.

```powershell
py -3.12 -m venv build/audio-env
.\build\audio-env\Scripts\python.exe -m pip install onnxruntime==1.32.0 numpy==2.5.5 lameenc==1.9.0 pypinyin==0.55.0 soundfile==0.14.0
.\build\audio-env\Scripts\python.exe tools/generate_audio.py --model-dir build/mandarin-model --ids 42
```

Omit `--ids 42` to rebuild the entire deck. Use `--kind word` or `--kind sentence` for one type of clip. To resume an interrupted full build, add `--skip-existing`. For a changed card, supply its ID and omit `--skip-existing` so its new clips replace the old ones. Adjust `--jobs 2` for the number of voice instances your computer can run at once. Downloads are required on the first build. The generator checks the cached source assets before use.

## Native recordings

The deck uses individually matched recordings by Yue Tan, Chen Wang, Wei Gao, Congcong, CanonNi and speakers from AISHELL-3. Most come from the Audio-cmn word and tone-syllable collections. Additional recordings come from the Shtooka Project, Lingua Libre and AISHELL-3. The file `human_words.json` identifies the source path and SHA-256 for each matched headword. The optional `human_sentences.json` catalog does the same for complete recorded examples, comparing both the displayed example text and pinyin. For an excerpt, it also gives the time boundaries inside the original recording. The generator checks the current word and displayed pinyin before choosing a recording. Changed or unmatched headwords use the same pinyin-controlled synthesizer as the example sentences. Recordings are level-matched, trimmed at the edges and encoded as MP3. [Source collection](https://github.com/hugolpz/audio-cmn/tree/f759a0f18f27690742957619e1248ed91e9b3f2c) · [Per-recording attribution and licenses](../web/audio-credits.txt)

Use `--recording-cache PATH` to keep the downloaded source recordings in a separate directory. The default cache is `recordings/` inside `--model-dir`. The model and recording cache can be removed after building the app.

## Sentence synthesis and pronunciation

Examples without a matching human recording use the mainland Mandarin voice from MyShell.ai’s MeloTTS-Chinese. The text and pinyin both come from the card. The build converts each reading into tone-numbered syllables, including neutral tones, the selected readings of polyphonic characters, connected third tones, and rhotic endings. Sentence punctuation supplies the pauses and question endings. The model generates phrases in context to retain connected-speech rhythm. The resulting audio is level-matched and encoded at 32 kHz, mono, 64 kbps. During release preparation, independent Mandarin speech recognition helped identify unclear takes for re-recording. The neural model introduces some natural variation between builds. [MeloTTS-Chinese model card](https://huggingface.co/myshell-ai/MeloTTS-Chinese)

The build downloads the full-precision ONNX conversion by Fangjun Kuang and its token table at revision `a0d5c6a264c0ef92d70d8661d8cc502d79627cd6`. The pinyin-to-phone table comes from the upstream MeloTTS code at revision `209145371cff8fc3bd60d7be902ea69cbdb7965a`. The expected SHA-256 checksums and immutable source URLs are in `generate_audio.py`. MyShell.ai publishes MeloTTS under the MIT license. [ONNX model and tokens](https://huggingface.co/csukuangfj/vits-melo-tts-zh_en/tree/a0d5c6a264c0ef92d70d8661d8cc502d79627cd6) · [Phone table](https://github.com/myshell-ai/MeloTTS/blob/209145371cff8fc3bd60d7be902ea69cbdb7965a/melo/text/opencpop-strict.txt) · [MIT license](licenses/MeloTTS.txt)
