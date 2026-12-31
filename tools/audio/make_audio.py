"""Gera a música e os efeitos em art/audio (WAV). Composições originais em tools/audio/songs,
tocadas com o SoundFont MuseScore_General (licença MIT); efeitos do catálogo plinkfx.
Precisa de FluidSynth, FFmpeg, Node, mido e do plugin tgma-audio.
Rodar: python tools/audio/make_audio.py <pasta scripts do plugin>"""
import glob, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "art", "audio")
# efeito do jogo: (som do catálogo, nível)
EFFECTS = {
    "build": ("ratchet", "ui"), "build_done": ("success", "ui"), "upgrade": ("scan", "ui"),
    "power_off": ("shutdown", "ui"), "power_on": ("machine", "ui"), "demolish": ("explosion-small", "ui"),
    "send": ("access-granted", "ui"),
    "select": ("confirm", "ui"), "locked": ("deny", "ui"),
}
LOOPS = ("music", "planets")  # trilhas em laço: partida e seleção de planeta
PIECES = ("alarm", "medal_1", "medal_2", "medal_3", "defeat")  # vinhetas: tocam uma vez


def wav(source, name):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", source, "-ar", "32000", "-ac", "2",
                    "-c:a", "pcm_s16le", "-bitexact", os.path.join(OUT, name + ".wav")], check=True)


def main(scripts):
    with tempfile.TemporaryDirectory() as tmp:
        for name in LOOPS + PIECES:
            out = os.path.join(tmp, name + ".ogg")
            command = [sys.executable, os.path.join(scripts, "render_music.py"), tmp,
                       os.path.join(HERE, "songs", name + ".py"), "--soundfont", "MuseScore_General.sf2", "-o", out]
            subprocess.run(command + (["--piece"] if name in PIECES else []), check=True)
            wav(out, name)
        for name, (sound, level) in EFFECTS.items():
            subprocess.run([sys.executable, os.path.join(scripts, "sfx_plinkfx.py"), tmp, sound, "--category", level], check=True)
            wav(os.path.join(tmp, "assets", "audio", sound + ".wav"), name)
    print("sons gerados")


if __name__ == "__main__":
    main(sys.argv[1])
