# SpotifyTouchBar 🎵

Spotify controls, album art, synced lyrics and a music visualizer on the MacBook Pro Touch Bar. Native Swift, no dependencies, MIT licensed.

Touch Bar pe: tumhari photo (tap = Instagram) · album photo (tap = Spotify) · ⏮ ⏯ ⏭ · gaane ka naam → 2 sec baad synced lyrics (animation ke saath) · white visualizer

## MacBook pe chalao (yahin build karo, warna "Apple could not verify" aata hai)
```bash
chmod +x build.sh
./build.sh
open build/SpotifyTouchBar.app
```
- Pehli baar "control Spotify" popup → **OK**
- Touch Bar ke right side tumhari photo + album photo aayegi → album photo tap karo = Spotify bar

Agar phir bhi "could not verify" aaye:
```bash
xattr -dr com.apple.quarantine build/SpotifyTouchBar.app
```

## Note
- Lyrics [lrclib.net](https://lrclib.net) se aate hain (gaane ka naam + artist wahan jata hai). Jis gaane ke synced lyrics nahi milte, uska sirf naam dikhta hai.
- Visualizer animation hai, asli audio nahi sunta.

## License
MIT — [LICENSE](LICENSE) dekho.
