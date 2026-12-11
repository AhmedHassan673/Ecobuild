<?php

header('Content-Type: application/json');

require_once __DIR__ . '/db.php';

try {
    // Get POST data
    $fullName = trim($_POST['fullName'] ?? '');
    $username = trim($_POST['username'] ?? '');
    $email = trim($_POST['email'] ?? '');
    $password = $_POST['password'] ?? '';

    // Server-side validation
    if (
        empty($fullName) ||
        empty($username) ||
        empty($email) ||
        empty($password)
    ) {
        echo json_encode([
            'success' => false,
            'message' => 'All fields are required'
        ]);
        exit;
    }

    if (strlen($username) < 3) {
        echo json_encode([
            'success' => false,
            'message' => 'Username must be at least 3 characters'
        ]);
        exit;
    }

    if (strlen($password) < 6) {
        echo json_encode([
            'success' => false,
            'message' => 'Password must be at least 6 characters'
        ]);
        exit;
    }

    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        echo json_encode([
            'success' => false,
            'message' => 'Invalid email format'
        ]);
        exit;
    }

    // Check if username already exists
    $stmt = $pdo->prepare(
        "SELECT id FROM users WHERE username = ?"
    );
    $stmt->execute([$username]);

    if ($stmt->fetch()) {
        echo json_encode([
            'success' => false,
            'message' => 'Username already exists'
        ]);
        exit;
    }

    // Check if email already exists
    $stmt = $pdo->prepare(
        "SELECT id FROM users WHERE email = ?"
    );
    $stmt->execute([$email]);

    if ($stmt->fetch()) {
        echo json_encode([
            'success' => false,
            'message' => 'Email already registered'
        ]);
        exit;
    }

    // Hash password before storing it
    $hashedPassword = password_hash(
        $password,
        PASSWORD_DEFAULT
    );

    // Insert new user
    $stmt = $pdo->prepare(
        "INSERT INTO users (full_name, username, email, password)
         VALUES (?, ?, ?, ?)"
    );

    $stmt->execute([
        $fullName,
        $username,
        $email,
        $hashedPassword
    ]);

    echo json_encode([
        'success' => true,
        'message' => 'Account created successfully! Redirecting to Home Page'
    ]);

} catch (PDOException $e) {

    error_log("Signup database error: " . $e->getMessage());

    http_response_code(500);

    echo json_encode([
        'success' => false,
        'message' => 'Unable to create account. Please try again.'
    ]);
}
