"""Verify the deployment floor in a built Finston app and its widget."""

from argparse import ArgumentParser
from pathlib import Path
import plistlib


def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="Path to a built Finston.app")
    app = parser.parse_args().app
    widget = app / "PlugIns" / "FinstonWidget.appex"

    for bundle in (app, widget):
        try:
            with (bundle / "Info.plist").open("rb") as info:
                minimum = plistlib.load(info).get("MinimumOSVersion")
        except (OSError, plistlib.InvalidFileException) as error:
            parser.exit(1, f"{bundle.name}: unable to read Info.plist: {error}\n")

        if minimum != "26.0":
            parser.exit(1, f"{bundle.name}: expected MinimumOSVersion 26.0, found {minimum!r}\n")
        print(f"{bundle.name}: MinimumOSVersion {minimum}")


if __name__ == "__main__":
    main()
