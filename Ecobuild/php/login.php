<?php

session_start();
header('Content-Type: application/json');

require_once __DIR__ . '/db.php';

try {

    $username = trim($_POST['username'] ?? '');
    $password = $_POST['password'] ?? '';

    if (empty($username) || empty($password)) {
        echo json_encode([
            'success' => false,
            'message' => 'Please enter both username and password'
        ]);
        exit;
    }

    $stmt = $pdo->prepare(
        "SELECT * FROM users WHERE username = ? OR email = ?"
    );

    $stmt->execute([$username, $username]);
    $user = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$user || !password_verify($password, $user['password'])) {
        echo json_encode([
            'success' => false,
            'message' => 'Invalid username or password'
        ]);
        exit;
    }

    session_regenerate_id(true);

    $stmt = $pdo->prepare(
        "UPDATE users SET last_login = NOW() WHERE id = ?"
    );

    $stmt->execute([$user['id']]);

    $_SESSION['user_id'] = $user['id'];
    $_SESSION['username'] = $user['username'];
    $_SESSION['full_name'] = $user['full_name'];
    $_SESSION['email'] = $user['email'];

    echo json_encode([
        'success' => true,
        'message' => 'Login successful!',
        'user' => [
            'id' => $user['id'],
            'username' => $user['username'],
            'full_name' => $user['full_name']
        ]
    ]);

} catch (PDOException $e) {

    error_log("Login database error: " . $e->getMessage());

    http_response_code(500);

    echo json_encode([
        'success' => false,
        'message' => 'Unable to process login. Please try again.'
    ]);
}
