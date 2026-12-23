# Art Diary

A digital art diary you can draw, paint and collage in. It has a leather cover, pages that turn, hundreds of peel-off stickers, and a cassette that dances to the music playing on your computer.

![The open diary with stickers and writing](pictures/open-diary.png)

## Two ways to use it

| | Website | Download (this page) |
|---|---|---|
| Works on | Phone, iPad, laptop | Windows 10 or 11 for the music |
| Install anything? | No | No, just unzip and double-click |
| Draw, paint, stickers, export | Yes | Yes |
| Cassette shows your song and dances | No | Yes |

**Website:** https://artdiary.lovisshhh52.workers.dev

## How to download it

1. Click the green **Code** button at the top of this page, then **Download ZIP**.
2. Right-click the ZIP file and choose **Extract All**. Don't skip this step: it won't start from inside the ZIP.
3. Open the extracted folder and double-click **Start Art Diary.cmd**.
4. The diary opens in your browser. Keep the black window open while you use it.
5. Play a song in Spotify, YouTube or another music app. Its name appears on the cassette.

To stop, close the black window. To use it again, double-click **Start Art Diary.cmd** again.

### If Windows shows a warning

Windows may say "Windows protected your PC", because the file came from the internet and isn't signed by a company. You can open both small files in Notepad and read exactly what they do. If you're happy with them, click **More info**, then **Run anyway**.

### Mac, or no music needed

Open **art-diary.html** in your browser. Everything works except the live cassette.

## What you can do

- **Draw and paint** with pens, pencils, brushes and any colour.
- **Peel stickers** and drop them on pages or on the cover.
- **Write text**, then move it where you want.
- **Keep several diaries**, each with its own cover and 20 pages.
- **Change the look** with paper styles and themes.
- **Save your art** as a picture or a PDF.
- **Control your music** with play, pause, next and previous on the cassette.

![The closed diary cover](pictures/cover.png)

## How it works

| File | What it does |
|---|---|
| `art-diary.html` | The whole diary: the page, tools and stickers |
| `Start Art Diary.cmd` | Starts the helper and opens the diary |
| `art-diary-server.ps1` | The music helper |

1. The start file runs the helper, which opens the diary at `http://localhost:8765/art-diary.html`. That address exists only on your own computer.
2. The helper asks Windows which song is playing, the same information you see in the Windows media controls.
3. It also measures how loud the bass, middle and high sounds are. The cassette uses those numbers to jump, spin and change colour.

A normal website isn't allowed to see what other apps are playing. That's why the music part needs this small helper.

## Privacy

- **Your drawings** are saved in your browser, on your computer. They aren't uploaded.
- **Your music:** the helper reads the song name and loudness only. No sound is recorded, saved or sent anywhere.
- **Internet:** the diary loads its lettering styles from Google Fonts.

Clearing your browser's site data deletes your diaries, so export the pages you want to keep. The website and the downloaded diary keep separate drawings.

## If something doesn't work

| Problem | Try this |
|---|---|
| "Some files are missing" | Extract the whole ZIP first, then start it from the extracted folder |
| The cassette shows no song | Press play in your music app, and check that the black window is still open |
| The cassette stays still for one app | Some apps don't tell Windows what they're playing. Try Spotify, or YouTube in Chrome or Edge |
| "Another program is using port 8765" | Close that program, or restart your computer, then try again |
| My drawings are missing | Use the same browser as before, and open it with **Start Art Diary.cmd** |
