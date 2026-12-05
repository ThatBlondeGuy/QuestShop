"""Build dist/QuestShop-<version>.zip, holding the QuestShop folder the game expects."""
import pathlib
import re
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent
NAME = "QuestShop"
INCLUDE = ["QuestShop.toc", "QuestShop.lua", "Libs", "LICENSE", "README.md", "CHANGELOG.md"]


def main():
    toc = (ROOT / f"{NAME}.toc").read_text(encoding="utf-8")
    version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
    out = ROOT / "dist" / f"{NAME}-{version}.zip"
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
        for entry in INCLUDE:
            path = ROOT / entry
            files = sorted(p for p in path.rglob("*") if p.is_file()) if path.is_dir() else [path]
            for file in files:
                archive.write(file, f"{NAME}/{file.relative_to(ROOT).as_posix()}")
    print(out)


if __name__ == "__main__":
    main()
