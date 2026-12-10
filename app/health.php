<?php
declare(strict_types=1);

require_once __DIR__ . '/db.php';
header('Content-Type: application/json; charset=utf-8');

try {
    db()->query('SELECT 1');
    http_response_code(200);
    echo json_encode([
        'status' => 'ok',
        'application' => 'task-manager',
        'database' => 'connected',
    ], JSON_UNESCAPED_SLASHES);
} catch (Throwable $exception) {
    error_log('Task Manager health check failed: ' . $exception->getMessage());
    http_response_code(503);
    echo json_encode([
        'status' => 'error',
        'application' => 'task-manager',
        'database' => 'unavailable',
    ], JSON_UNESCAPED_SLASHES);
}
