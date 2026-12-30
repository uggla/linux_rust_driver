#!/usr/bin/env python3
"""Print the locally served Reveal.js deck to PDF."""

import argparse

from playwright.sync_api import sync_playwright


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url", help="URL of the presentation in print mode")
    args = parser.parse_args()

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            headless=True,
            executable_path="/usr/bin/google-chrome",
        )
        page = browser.new_page()
        response = page.goto(args.url, wait_until="networkidle")
        if response is None or not response.ok:
            raise SystemExit(f"Could not load presentation: {args.url}")
        page.screenshot(path="/data/linux_rust_drivers.png", full_page=False)
        page.pdf(
            path="/data/linux_rust_drivers.pdf",
            print_background=True,
            display_header_footer=False,
            prefer_css_page_size=True,
        )
        browser.close()


if __name__ == "__main__":
    main()
