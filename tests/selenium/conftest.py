import os
import uuid

import pytest
from selenium import webdriver
from selenium.webdriver.chrome.service import Service

BASE_URL = os.environ.get("BASE_URL", "http://localhost").rstrip("/")
REPORT_DIR = os.environ.get("REPORT_DIR", "/reports")


@pytest.fixture(scope="session")
def base_url():
    return BASE_URL


@pytest.fixture(scope="session")
def driver():
    opts = webdriver.ChromeOptions()
    opts.binary_location = os.environ.get("CHROME_BIN", "/usr/bin/chromium")
    for arg in ("--headless=new", "--no-sandbox", "--disable-dev-shm-usage",
                "--disable-gpu", "--window-size=1366,900"):
        opts.add_argument(arg)
    service = Service(executable_path=os.environ.get("CHROMEDRIVER", "/usr/bin/chromedriver"))
    drv = webdriver.Chrome(service=service, options=opts)
    drv.implicitly_wait(2)
    yield drv
    drv.quit()


@pytest.fixture(scope="session")
def test_user():
    """A unique user per pipeline run, so tests never collide with old data."""
    suffix = uuid.uuid4().hex[:8]
    return {
        "full_name": "Selenium Mayor",
        "username": f"sel_{suffix}",
        "email": f"sel_{suffix}@ecobuild.test",
        "password": "Selenium#123",
    }


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    """Save a screenshot for every failed test (archived by Jenkins)."""
    outcome = yield
    report = outcome.get_result()
    if report.when == "call" and report.failed:
        drv = item.funcargs.get("driver")
        if drv is not None:
            shots = os.path.join(REPORT_DIR, "screenshots")
            os.makedirs(shots, exist_ok=True)
            drv.save_screenshot(os.path.join(shots, f"{item.name}.png"))
