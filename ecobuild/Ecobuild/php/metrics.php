<?php
// Prometheus metrics endpoint for EcoBuild (scraped by Prometheus on the tools server).
// Exposes application + database health in Prometheus text format.

header('Content-Type: text/plain; version=0.0.4');

$host = getenv('DB_HOST') ?: 'localhost';
$dbname = getenv('DB_NAME') ?: 'ecobuild';
$user = getenv('DB_USER') ?: 'root';
$pass = getenv('DB_PASSWORD') ?: '';

$dbUp = 0;
$users = 0;
$savedGames = 0;
$maxGreen = 0;
$maxLevel = 0;
$activeToday = 0;

$start = microtime(true);
try {
    $pdo = new PDO(
        "mysql:host=$host;dbname=$dbname;charset=utf8mb4",
        $user,
        $pass,
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_TIMEOUT => 3]
    );
    $dbUp = 1;
    $users = (int) $pdo->query('SELECT COUNT(*) FROM users')->fetchColumn();
    $savedGames = (int) $pdo->query('SELECT COUNT(*) FROM saved_games')->fetchColumn();
    $maxGreen = (int) $pdo->query('SELECT COALESCE(MAX(green_score),0) FROM saved_games')->fetchColumn();
    $maxLevel = (int) $pdo->query('SELECT COALESCE(MAX(city_level),0) FROM saved_games')->fetchColumn();
    $activeToday = (int) $pdo->query(
        'SELECT COUNT(*) FROM users WHERE last_login >= NOW() - INTERVAL 1 DAY'
    )->fetchColumn();
} catch (Throwable $e) {
    error_log('metrics: database unavailable: ' . $e->getMessage());
}
$dbLatency = microtime(true) - $start;

$metrics = [
    ['ecobuild_up', 'gauge', 'Backend PHP tier is responding', 1],
    ['ecobuild_db_up', 'gauge', 'Database tier reachable from backend (1 = up)', $dbUp],
    ['ecobuild_db_query_seconds', 'gauge', 'Time taken to run the metrics queries', round($dbLatency, 4)],
    ['ecobuild_users_total', 'gauge', 'Registered users', $users],
    ['ecobuild_saved_games_total', 'gauge', 'Saved cities', $savedGames],
    ['ecobuild_active_users_24h', 'gauge', 'Users who logged in during the last 24 hours', $activeToday],
    ['ecobuild_max_green_score', 'gauge', 'Highest green score on the leaderboard', $maxGreen],
    ['ecobuild_max_city_level', 'gauge', 'Highest city level on the leaderboard', $maxLevel],
];

foreach ($metrics as [$name, $type, $help, $value]) {
    echo "# HELP $name $help\n";
    echo "# TYPE $name $type\n";
    echo "$name $value\n";
}
