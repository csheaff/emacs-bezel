"""Run Bezel's ERT suite and build a portable package.el archive."""
# SPDX-License-Identifier: GPL-3.0-or-later

import argparse
import io
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def emacs(*args, home, **options):
    env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / "config"),
               XDG_CACHE_HOME=str(home / "cache"), XDG_DATA_HOME=str(home / "data"),
               XDG_STATE_HOME=str(home / "state"))
    for name in ("EMACSLOADPATH", "EMACSDATA", "EMACS_SERVER_FILE"):
        env.pop(name, None)
    cmd = [env.get("EMACS", "emacs"), "-Q", "--batch", "--eval",
           "(setq load-prefer-newer t native-comp-jit-compilation nil "
           "native-comp-enable-subr-trampolines nil)",
           *args]
    return subprocess.run(cmd, env=env, cwd=ROOT, check=True, **options)


def test(home):
    tests = sorted((ROOT / "test").glob("*-test.el"))
    if not tests:
        raise SystemExit("No test files found")
    files = [arg for path in tests for arg in ("-l", str(path))]
    emacs("-L", ".", *files, "-f", "ert-run-tests-batch-and-exit", home=home)


def package(home):
    # Derive the descriptor, requirements and version from the same header
    # package.el uses. Keep generated files outside the source tree.
    info = emacs("-l", "package", "--eval", """
        (with-temp-buffer
          (insert-file-contents "bezel.el")
          (let ((desc (package-buffer-info)))
            (package-generate-description-file desc (expand-file-name "~/bezel-pkg.el"))
            (princ (package-desc-full-name desc))))""",
                 home=home, stdout=subprocess.PIPE, text=True)
    name = info.stdout.strip()
    output = ROOT / "dist" / (name + ".tar")
    output.parent.mkdir(exist_ok=True)
    files = [ROOT / "bezel.el", *sorted(ROOT.glob("bezel-*.el"))]
    files = [p for p in files if p.name not in ("bezel-autoloads.el", "bezel-pkg.el")]
    files.extend([home / "bezel-pkg.el", ROOT / "README.md", ROOT / "LICENSE"])
    bundle = io.BytesIO()
    with tarfile.open(fileobj=bundle, mode="w", format=tarfile.USTAR_FORMAT) as archive:
        for path in files:
            # Fixed metadata avoids recording the builder's username and time.
            data = path.read_bytes()
            meta = tarfile.TarInfo(name + "/" + path.name)
            meta.size = len(data)
            archive.addfile(meta, io.BytesIO(data))
    output.write_bytes(bundle.getbuffer())
    print(output.relative_to(ROOT), flush=True)
    return output


def check_install(home, archive):
    # No source load path here. Check the installed package and its autoloads.
    emacs("-l", "package", "--eval", """
        (progn
          (setq package-archives nil package-check-signature nil)
          (package-initialize)
          (package-install-file (pop command-line-args-left))
          (dolist (cmd '(bezel-mode bezel-settings bezel-toggle-startup))
            (unless (and (commandp cmd) (autoloadp (symbol-function cmd)))
              (error "Missing autoload for %s" cmd)))
          (when (featurep 'bezel) (error "Eager package activation"))
          (call-interactively 'bezel-settings)
          (unless (and (eq major-mode 'bezel-settings-mode) (button-at (point))
                       bezel-sidebar-show-activity (not bezel-compact-roomier-tasks)
                       (not bezel-mode)
                       (not (bezel-startup-enabled-p)) (not (featurep 'roost)))
            (error "Unexpected default state"))
          (call-interactively 'bezel-toggle-startup)
          (unless (and (bezel-startup-enabled-p) (not bezel-mode))
            (error "Startup switch changed this session"))
          (bezel-toggle-startup)
          (unless (and (condition-case nil (progn (bezel-mode 1) nil) (user-error t))
                       (not bezel-mode) (not (bezel-startup-enabled-p))
                       (not (memq 'bezel-compact custom-enabled-themes))
                       (not (memq 'bezel-compact--apply enable-theme-functions)))
            (error "Text-only fallback failed"))
          (message "Package installation and startup checks passed"))""",
          str(archive), home=home)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("test", "package", "check"))
    action = parser.parse_args().action
    if action in ("test", "check"):
        with tempfile.TemporaryDirectory(prefix="bezel-test-") as tmp:
            test(Path(tmp))
    if action in ("package", "check"):
        with tempfile.TemporaryDirectory(prefix="bezel-package-") as tmp:
            archive = package(Path(tmp))
            if action == "check":
                check_install(Path(tmp), archive)
