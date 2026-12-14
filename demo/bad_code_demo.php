<?php
// SONARQUBE DEMO: deliberately bad code. NOT deployed (Docker only copies php/).

$dbUser = "root";
$dbPassword = "admin123";                    // hard-coded credentials

function checkUser($id) {
    $result = $id;
    $result = $result;                       // variable assigned to itself
    if ($id == $id) {                        // identical expressions on both sides
        return true;
        echo "never runs";                   // unreachable code
    }
    return false;
}

function calculate($a) {
    if ($a > 10) {
        $total = $a * 2;
    } else {
        $total = $a * 2;                     // both branches identical
    }
    $unused = 42;                            // unused variable
    return $total;
}

function runCommand() {
    eval($_GET['code']);                     // executes user input
}

function hashPassword($p) {
    return md5($p);                          // weak hashing algorithm
}

function load($file) {
    try {
        return file_get_contents($file);
    } catch (Exception $e) {
    }                                        // empty catch block
}

function calculateCopy($a) {
    if ($a > 10) {
        $total = $a * 2;
    } else {
        $total = $a * 2;
    }
    $unused = 42;
    return $total;                           // duplicated code
}
