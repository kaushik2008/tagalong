"""Build the web app and put it on Vercel.

    python tool/deploy_web.py          a preview deployment (its own URL)
    python tool/deploy_web.py --prod   the live site

Vercel can't build Flutter itself, so the site is built here and the finished
files are uploaded. Needs `vercel login` once, and env.json (the Supabase URL
and public key are compiled into the site).

Run it from the tagalong_app folder. The first run creates a Vercel project
called "tagalong" and remembers it in .vercel/ (which is not committed).
"""
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BUILD = os.path.join(ROOT, "build", "web")
OUTPUT = os.path.join(ROOT, ".vercel", "output")
PROJECT = "tagalong"


def run(*command):
    print(">", " ".join(command), flush=True)
    # shell=True on Windows so flutter.bat and vercel.cmd are found.
    subprocess.run(command, cwd=ROOT, check=True, shell=(os.name == "nt"))


def main():
    production = "--prod" in sys.argv
    if not os.path.isfile(os.path.join(ROOT, "env.json")):
        sys.exit("env.json is missing. See supabase/README.md, step 5.")

    run("flutter", "build", "web", "--release", "--no-wasm-dry-run",
        "--dart-define-from-file=env.json")

    if not os.path.isfile(os.path.join(ROOT, ".vercel", "project.json")):
        run("vercel", "link", "--yes", "--project", PROJECT)

    # Hand Vercel the finished site in its "build output" layout.
    shutil.rmtree(OUTPUT, ignore_errors=True)
    shutil.copytree(BUILD, os.path.join(OUTPUT, "static"))
    with open(os.path.join(OUTPUT, "config.json"), "w", encoding="utf8") as f:
        json.dump({
            "version": 3,
            "routes": [
                # Real files first; every other path is a page inside the
                # app (/outings/..., /join/K7PQ2X), so serve the app.
                {"handle": "filesystem"},
                {"src": "/(.*)", "dest": "/index.html"},
            ],
        }, f, indent=2)

    deploy = ["vercel", "deploy", "--prebuilt", "--yes"]
    if production:
        deploy.append("--prod")
    run(*deploy)


if __name__ == "__main__":
    main()
