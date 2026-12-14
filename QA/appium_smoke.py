"""Run native Appium smoke and gesture checks against an isolated simulator."""

from argparse import ArgumentParser
from calendar import monthrange
from datetime import date
import json
from pathlib import Path
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4
from xml.etree import ElementTree


ELEMENT = "element-6066-11e4-a52e-4f735466cecf"
BUNDLE = "dev.expenses.tracker"


class IOS:
    def __init__(self, server, udid, app):
        self.server = server.rstrip("/")
        self.session = ""
        self.arguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        self.environment = {"EXPENSES_TEST_STORE": str(uuid4())}
        result = self.send("POST", "/session", {
            "capabilities": {"alwaysMatch": {
                "platformName": "iOS",
                "appium:automationName": "XCUITest",
                "appium:udid": udid,
                "appium:app": str(app),
                "appium:noReset": True,
                "appium:processArguments": {"args": self.arguments, "env": self.environment},
                "appium:derivedDataPath": "/private/tmp/expenses-qa-wda",
                "appium:wdaLaunchTimeout": 120_000,
                "appium:wdaLocalPort": 8111,
            }}
        })
        self.session = "/session/" + result["sessionId"]

    def send(self, method, path, body=None):
        request = Request(
            self.server + path,
            data=json.dumps(body).encode() if body is not None else None,
            headers={"Content-Type": "application/json"},
            method=method,
        )
        with urlopen(request, timeout=180) as response:
            return json.load(response)["value"]

    def command(self, method, path, body=None):
        return self.send(method, self.session + path, body)

    def find(self, value, timeout=7, strategy="accessibility id"):
        deadline = time.monotonic() + timeout
        while True:
            try:
                return self.command("POST", "/element", {"using": strategy, "value": value})[ELEMENT]
            except HTTPError as error:
                if error.code != 404 or time.monotonic() >= deadline:
                    raise AssertionError(f"Element not found: {value}") from error
                time.sleep(0.2)

    def elements(self, value, strategy="accessibility id"):
        matches = self.command("POST", "/elements", {"using": strategy, "value": value})
        return [item[ELEMENT] for item in matches]

    def tap(self, value):
        self.command("POST", f"/element/{self.find(value)}/click", {})

    def tap_tab(self, title):
        query = f"label BEGINSWITH {json.dumps(title)} AND visible == 1"
        element = self.find(query, strategy="-ios predicate string")
        self.command("POST", f"/element/{element}/click", {})

    def type(self, value, text):
        self.command("POST", f"/element/{self.find(value)}/value", {"text": text})

    def label(self, value):
        return self.command("GET", f"/element/{self.find(value)}/attribute/label")

    def bounds(self, value):
        return self.command("GET", f"/element/{self.find(value)}/rect")

    def wait_for_count(self, value, count, timeout=12):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if len(self.elements(value)) == count:
                return
            time.sleep(0.2)
        raise AssertionError(f"Expected {count} matches for {value}")

    def mobile(self, name, arguments):
        return self.command("POST", "/execute/sync", {"script": f"mobile: {name}", "args": [arguments]})

    def relaunch(self):
        self.mobile("terminateApp", {"bundleId": BUNDLE})
        self.mobile("launchApp", {"bundleId": BUNDLE, "arguments": self.arguments, "environment": self.environment})

    def touch(self, start, end=None, hold=0, move=320):
        def position(point, duration):
            return {"type": "pointerMove", "duration": duration, "origin": "viewport",
                    "x": round(point[0]), "y": round(point[1])}

        sequence = [position(start, 0), {"type": "pointerDown", "button": 0}]
        if hold:
            sequence.append({"type": "pause", "duration": hold})
        if end:
            sequence.append(position(end, move))
        sequence.append({"type": "pointerUp", "button": 0})
        self.command("POST", "/actions", {"actions": [
            {"type": "pointer", "id": "finger", "parameters": {"pointerType": "touch"}, "actions": sequence}
        ]})

    def close(self):
        self.command("DELETE", "")


def center(rect):
    return (rect["x"] + rect["width"] / 2, rect["y"] + rect["height"] / 2)


def exercise(driver):
    driver.relaunch()
    driver.find("No operations")
    assert driver.bounds("add-expense")["height"] >= 44
    assert driver.label("add-expense") == "Add expense"
    driver.tap("add-expense")
    driver.tap("expense-amount")
    driver.type("expense-amount", "13")
    driver.tap("expense-save")
    assert "13.00" in driver.label("history-month-total")
    assert "13.00" in driver.label("history-day-total")

    driver.relaunch()
    assert "13.00" in driver.label("expense-row")
    print("PASS TC-0001 and TC-0016: entry, daily/monthly totals, and relaunch", flush=True)

    driver.tap_tab("Settings")
    theme = driver.find("appearance-picker")
    assert driver.command("GET", f"/element/{theme}/attribute/value") in ["System", "Dark", "Light"]
    driver.tap("Payment methods")
    rect = driver.bounds("Bank card")
    x, y = center(rect)
    driver.touch((x, y + 60), (x, y - 10))
    driver.find("Bank card")

    rect = driver.bounds("Bank card")
    _, y = center(rect)
    driver.touch((rect["x"] + rect["width"] * 0.85, y), (rect["x"] + rect["width"] * 0.32, y))
    driver.tap("Remove")
    if driver.elements("PopoverDismissRegion"):
        driver.tap("PopoverDismissRegion")
    else:
        driver.tap("Cancel")
    driver.find("Bank card")
    print("PASS TC-0004 and TC-0007: accessibility metadata, row swipe, and cancel", flush=True)

    driver.tap("Bank card")
    name = driver.find("choice-name")
    assert driver.command("GET", f"/element/{name}/attribute/value") == "Bank card"
    assert driver.command("GET", f"/element/{name}/attribute/label") == "Name"
    driver.tap("Cancel")
    driver.tap("Add item")
    name = driver.find("choice-name")
    assert driver.command("GET", f"/element/{name}/attribute/value") != "Bank card"
    driver.tap("Cancel")
    print("PASS TC-0024: edit opens with the correct name and Add opens empty", flush=True)
    driver.touch(center(driver.bounds("Bank card")), hold=950)
    driver.find("Remove")
    screen = driver.command("GET", "/window/rect")
    driver.touch((screen["width"] * 0.85, screen["height"] * 0.75))
    driver.find("Bank card")
    print("PASS TC-0008: tap and context menu", flush=True)

    driver.tap_tab("Analytics")
    driver.find("Spending by category")
    rect = driver.command("GET", "/window/rect")
    x = rect["width"] * 0.5
    height = rect["height"]
    driver.touch((x, height * 0.65), (x, height * 0.28))
    driver.find("Spending by category")
    category_row = driver.find(
        "type == 'XCUIElementTypeButton' AND name BEGINSWITH 'analytics-category-' AND label CONTAINS 'Food' AND visible == 1",
        strategy="-ios predicate string",
    )
    row_identifier = driver.command("GET", f"/element/{category_row}/attribute/name")
    category_id = row_identifier.removeprefix("analytics-category-")
    driver.tap(f"analytics-category-details-{category_id}")
    driver.find("View category expenses")
    driver.tap("View category expenses")
    assert "13.00" in driver.label("expense-row")
    driver.tap("Done")
    driver.tap("Done")
    driver.tap("Trend")
    driver.touch((x, height * 0.38), (x, height * 0.8))
    heading = driver.bounds("Spending over time")
    today = date.today()
    days = monthrange(today.year, today.month)[1]
    plot_width = rect["width"] - heading["x"] * 2 - 18
    bar_x = heading["x"] + (today.day - 0.5) / days * plot_width
    bar_y = heading["y"] + heading["height"] + 85
    driver.touch((bar_x, bar_y))
    driver.tap("analytics-trend-expenses")
    assert "13.00" in driver.label("expense-row")
    print("PASS TC-0009: chart-area scroll, category drilldown, and bar drilldown", flush=True)


def exercise_receipts(driver):
    def reveal_receipts():
        screen = driver.command("GET", "/window/rect")
        x, height = screen["width"] / 2, screen["height"]
        for _ in range(4):
            if driver.elements("receipt-add"):
                return
            driver.touch((x, height * 0.75), (x, height * 0.4))

    driver.relaunch()
    driver.find("No operations")
    driver.tap("add-expense")
    driver.tap("expense-amount")
    driver.type("expense-amount", "13")
    driver.tap("expense-dismiss-keyboard")
    reveal_receipts()
    driver.tap("receipt-add")

    driver.find("photosView_content_scroll_view")
    picker = ElementTree.fromstring(driver.command("GET", "/source"))
    photos = [node for node in picker.iter("XCUIElementTypeImage") if (node.get("label") or "").startswith("Photo,")]
    assert len(photos) >= 2, "Prepare two recent synthetic photos in the QA simulator"
    for photo in photos[:2]:
        driver.touch(center({key: int(photo.attrib[key]) for key in ("x", "y", "width", "height")}))
    driver.tap("Add")
    driver.wait_for_count("receipt-photo", 2)
    driver.tap("expense-save")
    driver.wait_for_count("expense-save", 0)

    driver.relaunch()
    driver.tap("expense-row")
    reveal_receipts()
    driver.wait_for_count("receipt-photo", 2)
    for index in range(2):
        thumbnail = driver.elements("receipt-photo")[index]
        location = driver.command("GET", f"/element/{thumbnail}/rect")
        driver.touch(center(location))
        driver.find("receipt-preview-done")
        driver.find("receipt-image")
        driver.tap("receipt-preview-done")
        driver.wait_for_count("receipt-photo", 2)
    driver.tap("receipt-remove")
    driver.tap("expense-save")
    driver.wait_for_count("expense-save", 0)
    driver.relaunch()
    driver.tap("expense-row")
    reveal_receipts()
    driver.wait_for_count("receipt-photo", 1)
    print("PASS TC-0020: imported two photos, reopened both, removed one, and verified persistence", flush=True)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:4727")
    parser.add_argument("--udid", required=True)
    parser.add_argument("--app", required=True, type=Path)
    parser.add_argument("--failure-source", type=Path)
    parser.add_argument("--scenario", choices=("smoke", "receipts"), default="smoke")
    args = parser.parse_args()
    driver = IOS(args.url, args.udid, args.app.resolve())
    try:
        (exercise_receipts if args.scenario == "receipts" else exercise)(driver)
    except AssertionError:
        if args.failure_source:
            args.failure_source.write_text(driver.command("GET", "/source"))
        raise
    finally:
        driver.close()


if __name__ == "__main__":
    main()
