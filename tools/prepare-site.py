"""Build isolated preview, ad hoc beta DMG, and notarized release sites."""
import argparse
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "landing-page"
DIST = ROOT / "dist"
ASSETS = ("claude.png", "codex.png", "geist.woff2", "LICENSE-lobe-icons.txt",
          "OFL-Geist.txt", "aihub-icon.png", "aihub-dark.png", "aihub-light.png",
          "summary-dark.png", "summary-light.png")
PLIST = plistlib.loads((ROOT / "macos/Info.plist").read_bytes())
VERSION = PLIST["CFBundleShortVersionString"]
LABEL = VERSION.removesuffix(".0")


def replace_one(html, pattern, replacement):
    updated, count = re.subn(pattern, lambda _: replacement, html, flags=re.S)
    if count != 1:
        raise SystemExit(f"Confira o modelo da página. Ocorrências de {pattern!r} = {count}")
    return updated


def beta(html, assets):
    name = f"AIHub-{VERSION}-beta-macOS-arm64.dmg"
    source = SOURCE / "assets" / name
    if html.count(f"assets/{name}") != 2:
        raise SystemExit("Confira os caminhos do DMG e do SHA-256 no HTML.")
    checksum = source.with_suffix(".dmg.sha256")
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    if checksum.read_text().strip() != f"{digest}  {name}":
        raise SystemExit("O DMG não corresponde ao SHA-256.")
    size = f"{source.stat().st_size / 1000000:.1f}".replace(".", ",")
    html = replace_one(html, r'<span id="file-size">.*?</span>', f'<span id="file-size">{size} MB</span>')
    html = replace_one(html, r'<code id="sha256">.*?</code>', f'<code id="sha256">{digest}</code>')
    for path in (source, checksum):
        shutil.copyfile(path, assets / path.name)
    return html


def preview(html):
    html = replace_one(html, r'<a class="primary" id="header-download".*?</a>',
                       '<a class="primary" href="#exemplo">Testar</a>')
    html = replace_one(html, r'<a class="primary" id="hero-download".*?</a>',
                       '<a class="primary" href="#produto">Ver o app</a>')
    html = replace_one(html, r'<span class="pill">.*?</span>',
                       '<span class="pill"><i></i>Em breve <b>·</b> Gratuito para macOS</span>')
    html = replace_one(html, r'<section id="download">.*?</section>', '''<section id="download">
        <h2>Primeiro no Mac.</h2>
        <p>Estamos preparando o download gratuito para macOS.<br />
          Enquanto isso, experimente o AIHub no navegador com dados de exemplo.</p>
        <a class="primary" href="#exemplo">Explorar exemplo</a>
        <small>macOS 14 ou superior · Apple Silicon (M1 ou posterior)</small>
        <small class="platforms">Versões para Windows e Linux em desenvolvimento.</small>
      </section>''')
    if ".zip" in html.lower() or 'href="#download"' in html or "Baixar" in html:
        raise SystemExit("A prévia ainda aponta para um download.")
    return html


def check_app(app):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    for key in ("CFBundleVersion", "CFBundleShortVersionString", "LSMinimumSystemVersion"):
        if info[key] != PLIST[key]:
            raise SystemExit(f"Pacote divergente em {key}")
    subprocess.run(["codesign", "--verify", "--strict", app], check=True)
    subprocess.run(["syspolicy_check", "distribution", app], check=True)
    subprocess.run(["xcrun", "stapler", "validate", app], check=True)
    subprocess.run(["spctl", "--assess", "--type", "execute", "--verbose=2", app], check=True)
    if info["CFBundleIdentifier"] == PLIST["CFBundleIdentifier"]:
        raise SystemExit("Aplicativo com identificador de prévia.")
    return json.loads((app / "Contents/Resources/Pix.json").read_bytes())


def release(html, app, assets, work):
    offer = check_app(app)
    name = f"AIHub-{VERSION}-macOS-arm64.zip"
    archive = assets / name
    subprocess.run(["ditto", "-c", "-k", "--keepParent", app, archive], check=True)
    subprocess.run(["ditto", "-x", "-k", archive, work / "unpacked"], check=True)
    extracted = work / "unpacked/AIHub.app"
    check_app(extracted)
    subprocess.run([extracted / "Contents/MacOS/AIHub", "--self-test"], check=True)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    (assets / (name + ".sha256")).write_text(f"{digest}  {name}\n")
    html = replace_one(html, r'<!-- beta-guide -->.*?<!-- /beta-guide -->', "")
    html = replace_one(html, r'<!-- beta-intro -->.*?<!-- /beta-intro -->', f'''<p>Abra o ZIP e arraste o AIHub para Aplicativos.</p>
        <div id="build-note">Assinado com Developer ID e notarizado pela Apple ·
          <a href="assets/{name}.sha256" download>SHA-256</a></div>''')
    html = replace_one(html, r'assets/AIHub-[0-9.]+-beta-macOS-arm64\.dmg', "assets/" + name)
    html = replace_one(html, r'<span id="file-size">.*?</span>', 'ZIP')
    html = html.replace('<span class="file-type">DMG</span>', '')
    return html, offer


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--beta", action="store_true", help="Beta pública com assinatura local e DMG")
    mode.add_argument("--release-app", type=Path, help="AIHub.app assinado e notarizado")
    args = parser.parse_args()
    target = DIST / ("lancamento" if args.release_app else "beta-publica" if args.beta else "pre-lancamento")
    DIST.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DIST) as tmp:
        work = Path(tmp)
        site = work / "site"
        assets = site / "assets"
        assets.mkdir(parents=True)
        for filename in ASSETS:
            shutil.copyfile(SOURCE / "assets" / filename, assets / filename)
        shutil.copyfile(SOURCE / "site.css", site / "site.css")
        html = (SOURCE / "index.html").read_text()
        if f"Baixar AIHub {LABEL} <span" not in html or f"AIHub {LABEL} <span" not in html:
            raise SystemExit("Atualize a versão na página antes de publicar.")
        if not args.beta:
            html = replace_one(html, r' <span class="channel">Beta pública</span>', "")
            html = replace_one(html, r'<!-- beta-goal -->.*?<!-- /beta-goal -->', "")
        if args.release_app:
            html, offer = release(html, args.release_app.resolve(), assets, work)
        else:
            html = beta(html, assets) if args.beta else preview(html)
            raw = (SOURCE / "assets/offer.js").read_text().strip()
            offer = json.loads(raw.removeprefix("window.aihubOffer = ").removesuffix(";"))
        expected = (ROOT / "macos/Pix.txt").read_text().strip()
        if (offer or {}).get("code", "") != expected:
            raise SystemExit("Confira o Pix antes de distribuir a página.")
        (assets / "offer.js").write_text("window.aihubOffer = " + json.dumps(offer) + ";\n")
        (site / "index.html").write_text(html)
        if not args.release_app:
            if args.beta and html != (SOURCE / "index.html").read_text():
                (SOURCE / "index.html").write_text(html)
            output = shutil.make_archive(str(work / target.name), "zip", root_dir=site)
            Path(output).replace(target.with_suffix(".zip"))
        if target.exists():
            target.rename(work / "previous")
        site.rename(target)
        print(f"Site preparado em {target}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"Publicação interrompida na verificação com {error.cmd[0]}.") from None
