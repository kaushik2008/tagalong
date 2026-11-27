"""Build the web app and put it on Vercel.

    python tool/deploy_web.py          a preview deployment (its own URL)
    python tool/deploy_web.py --prod   the live site

Vercel can't build Flutter itself, so the site is built here and the finished
files are uploaded. Needs `vercel login` once, and env.json (the Supabase URL
and public key are compiled into the site).

Run it from the tagalong_app folder. The first run creates a Vercel project
called "tagalong" and remembers it in .vercel/ (which is not committed).

The upload is made from a staging folder outside this git repository. When
it is made from inside, Vercel attaches the latest commit to the deployment,
and on the free plan refuses it if it can't match the commit's author email
to the Vercel account (commits made with GitHub's private "noreply" email
don't match). If you connect your GitHub account in Vercel's account
settings, that check passes and the staging step is no longer needed.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BUILD = os.path.join(ROOT, "build", "web")
LINK = os.path.join(ROOT, ".vercel", "project.json")
STAGE = os.path.join(tempfile.gettempdir(), "tagalong-vercel-upload")
PROJECT = "tagalong"


def run(*command, cwd=ROOT):
    print(">", " ".join(command), flush=True)
    # shell=True on Windows so flutter.bat and vercel.cmd are found.
    subprocess.run(command, cwd=cwd, check=True, shell=(os.name == "nt"))


def main():
    production = "--prod" in sys.argv
    if not os.path.isfile(os.path.join(ROOT, "env.json")):
        sys.exit("env.json is missing. See supabase/README.md, step 5.")

    run("flutter", "build", "web", "--release", "--no-wasm-dry-run",
        "--dart-define-from-file=env.json")

    if not os.path.isfile(LINK):
        run("vercel", "link", "--yes", "--project", PROJECT)

    # Lay the finished site out the way Vercel expects a pre-built one.
    output = os.path.join(STAGE, ".vercel", "output")
    shutil.rmtree(STAGE, ignore_errors=True)
    shutil.copytree(BUILD, os.path.join(output, "static"))
    shutil.copy(LINK, os.path.join(STAGE, ".vercel", "project.json"))
    with open(os.path.join(output, "config.json"), "w", encoding="utf8") as f:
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
    run(*deploy, cwd=STAGE)


if __name__ == "__main__":
    main()
