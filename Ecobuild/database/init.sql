
CREATE DATABASE IF NOT EXISTS ecobuild;
USE ecobuild;

-- Users table
CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    username VARCHAR(50) NOT NULL UNIQUE,
    email VARCHAR(255) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    last_login DATETIME DEFAULT NULL
);

-- Saved games table
CREATE TABLE IF NOT EXISTS saved_games (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL UNIQUE,
    game_state JSON NOT NULL,
    city_level INT NOT NULL DEFAULT 1,
    green_score INT NOT NULL DEFAULT 0,
    money BIGINT NOT NULL DEFAULT 10000,
    saved_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_saved_games_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);

-- User settings table
CREATE TABLE IF NOT EXISTS settings (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL UNIQUE,
    audio TINYINT(1) NOT NULL DEFAULT 1,
    difficulty VARCHAR(20) NOT NULL DEFAULT 'normal',
    graphics VARCHAR(20) NOT NULL DEFAULT 'medium',
    key_sensitivity INT NOT NULL DEFAULT 5,
    CONSTRAINT fk_settings_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);
