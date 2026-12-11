"""
Selenium UI tests for the EcoBuild authentication flow (sign-up + login).

This is the "small patch" of the application under automated browser tests:
it exercises all three tiers end-to-end — the HTML/JS frontend, the PHP
backend (signup.php / login.php) and the MySQL users table.
Tests run in order and share one freshly generated user.
"""
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

TIMEOUT = 15


def wait(driver):
    return WebDriverWait(driver, TIMEOUT)


def fill_signup(driver, base_url, user, confirm=None):
    driver.get(f"{base_url}/signup.html")
    wait(driver).until(EC.visibility_of_element_located((By.ID, "fullName")))
    driver.find_element(By.ID, "fullName").send_keys(user["full_name"])
    driver.find_element(By.ID, "username").send_keys(user["username"])
    driver.find_element(By.ID, "email").send_keys(user["email"])
    driver.find_element(By.ID, "password").send_keys(user["password"])
    driver.find_element(By.ID, "confirmPassword").send_keys(confirm or user["password"])
    driver.find_element(By.CSS_SELECTOR, "form button[type=submit]").click()


def open_login(driver, base_url, username, password):
    driver.get(f"{base_url}/index.html")
    wait(driver).until(EC.element_to_be_clickable(
        (By.XPATH, "//button[contains(@onclick, 'loginModal')]"))).click()
    wait(driver).until(EC.visibility_of_element_located((By.ID, "loginModal")))
    driver.find_element(By.ID, "username").send_keys(username)
    driver.find_element(By.ID, "password").send_keys(password)
    driver.find_element(By.CSS_SELECTOR, "#loginModal button[type=submit]").click()


def message_text(driver, element_id):
    box = wait(driver).until(EC.visibility_of_element_located((By.ID, element_id)))
    wait(driver).until(lambda d: box.text.strip() != "")
    return box.text.strip()


def test_01_landing_page_loads(driver, base_url):
    driver.get(f"{base_url}/index.html")
    assert "EcoBuild" in driver.title
    assert driver.find_element(By.XPATH, "//button[contains(@onclick, 'loginModal')]").is_displayed()
    assert driver.find_element(By.XPATH, "//button[contains(@onclick, 'signup.html')]").is_displayed()


def test_02_signup_rejects_mismatched_passwords(driver, base_url, test_user):
    fill_signup(driver, base_url, test_user, confirm="Different#999")
    assert "don't match" in message_text(driver, "messageBox")


def test_03_signup_creates_account(driver, base_url, test_user):
    fill_signup(driver, base_url, test_user)
    msg = message_text(driver, "messageBox")
    assert "Account created" in msg, msg
    assert "success" in driver.find_element(By.ID, "messageBox").get_attribute("class")


def test_04_signup_rejects_duplicate_username(driver, base_url, test_user):
    fill_signup(driver, base_url, test_user)
    assert "Username already exists" in message_text(driver, "messageBox")


def test_05_login_rejects_wrong_password(driver, base_url, test_user):
    open_login(driver, base_url, test_user["username"], "WrongPassword!1")
    assert "Invalid username or password" in message_text(driver, "loginMsg")


def test_06_login_redirects_to_home(driver, base_url, test_user):
    open_login(driver, base_url, test_user["username"], test_user["password"])
    assert "Welcome back" in message_text(driver, "loginMsg")
    wait(driver).until(EC.url_contains("home.html"))
    assert "Home - EcoBuild" in driver.title


def test_07_leaderboard_renders(driver, base_url):
    """Regression test for the leaderboard patch: the board used to stay on
    "Loading..." because load() crashed on page load."""
    driver.get(f"{base_url}/leaderboard.html")
    assert "Leaderboard" in driver.title
    board = wait(driver).until(EC.presence_of_element_located((By.ID, "boardList")))
    wait(driver).until(lambda d: board.text.strip() != "Loading...")
    assert "Mayor" in board.text  # header row rendered from the API response


def test_08_leaderboard_filter_switch(driver, base_url):
    driver.get(f"{base_url}/leaderboard.html")
    level_btn = wait(driver).until(EC.element_to_be_clickable(
        (By.XPATH, "//button[contains(@onclick, \"'level'\")]")))
    level_btn.click()
    wait(driver).until(lambda d: "active" in level_btn.get_attribute("class"))
    board = driver.find_element(By.ID, "boardList")
    wait(driver).until(lambda d: "Mayor" in board.text)
