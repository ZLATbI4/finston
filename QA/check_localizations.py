"""Check language coverage and format arguments in a built app and its widget."""

from argparse import ArgumentParser
from collections import Counter
from pathlib import Path
import plistlib
import re


LANGUAGES = ("en", "ru", "th", "ro", "bg", "uk", "ja", "id", "de", "es", "es-MX", "pl", "tr")
FORMAT_ARGUMENT = re.compile(r"%(?:[1-9][0-9]*\$)?(@|lld|ld|d|%)")


def translations(bundle: Path, language: str) -> dict[str, str]:
    return plistlib.loads((bundle / f"{language}.lproj" / "Localizable.strings").read_bytes())


def verify(bundle: Path) -> None:
    reference = translations(bundle, "en")
    for language in LANGUAGES:
        current = translations(bundle, language)
        if set(reference) != set(current):
            missing = sorted(reference.keys() - current.keys())
            unknown = sorted(current.keys() - reference.keys())
            raise ValueError(f"{bundle.name} {language}: missing {missing}, unknown {unknown}")
        for key, english in reference.items():
            value = current[key]
            if not value.strip():
                raise ValueError(f"{bundle.name} {language}: empty value for {key}")
            if Counter(FORMAT_ARGUMENT.findall(english)) != Counter(FORMAT_ARGUMENT.findall(value)):
                raise ValueError(f"{bundle.name} {language}: unexpected format arguments for {key}")
    print(f"{bundle.name}: {len(reference)} keys in {len(LANGUAGES)} languages")


def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="Path to a built Finston.app")
    arguments = parser.parse_args()
    try:
        verify(arguments.app)
        widget = arguments.app / "PlugIns" / "FinstonWidget.appex"
        verify(widget)
        for bundle in (arguments.app, widget):
            info = plistlib.loads((bundle / "Info.plist").read_bytes())
            if info.get("CFBundleDisplayName") != "Finston":
                raise ValueError(f"Unexpected display name for {bundle.name}")
        for language in LANGUAGES:
            if "Finston" not in translations(widget, language)["widget.open"]:
                raise ValueError(f"Unexpected widget action name for {language}")
            info = plistlib.loads((arguments.app / f"{language}.lproj" / "InfoPlist.strings").read_bytes())
            if info.get("CFBundleDisplayName") != "Finston":
                raise ValueError(f"Unexpected app name for {language}")
    except (OSError, ValueError, plistlib.InvalidFileException) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
