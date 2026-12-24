"""Baixa as texturas fotográficas usadas pelos geradores de arte, do ambientCG (licença CC0 1.0,
https://ambientcg.com). Só extrai imagens, cada conjunto em sua pasta. Rodar: python tools/art/download_textures.py"""
import io, os, urllib.request, zipfile

SETS = ["Ground037_2K", "Ground054_2K", "Ground103_2K", "Gravel023_1K", "Grass004_1K", "Moss002_1K",
        "Rock051_2K", "Rock058_1K", "Bark012_1K", "LeafSet010_1K", "LeafSet026_1K", "LeafSet030_1K",
        "Foliage001_1K", "Metal032_1K", "Metal049A_1K", "DiamondPlate009_1K", "Metal055A_1K"]
MAPS = ("_Color.jpg", "_NormalGL.jpg", "_Roughness.jpg", "_Opacity.jpg", "_Metalness.jpg")
OUT = os.path.join(os.path.dirname(__file__), "textures")

for entry in SETS:
    name, res = entry.rsplit("_", 1)
    folder = os.path.join(OUT, name)
    if os.path.isdir(folder):
        continue
    url = "https://ambientcg.com/get?file=%s_%s-JPG.zip" % (name, res)
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "asset-fetch"})
        data = urllib.request.urlopen(request, timeout=90).read()
        archive = zipfile.ZipFile(io.BytesIO(data))
        os.makedirs(folder)
        for item in archive.namelist():
            for suffix in MAPS:
                if item.endswith(suffix):
                    with open(os.path.join(folder, suffix[1:].lower()), "wb") as handle:
                        handle.write(archive.read(item))
        print(name, "%.1f MB" % (len(data) / 1e6), sorted(os.listdir(folder)))
    except Exception as error:  # segue para o próximo e mostra qual falhou
        print(name, "FALHOU:", error)
