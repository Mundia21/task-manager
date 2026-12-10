<?php
declare(strict_types=1);

/**
 * Create (and reuse) a PDO connection to the Task Manager database.
 *
 * Local XAMPP defaults are provided for development. Docker/AWS can override
 * these values with environment variables without changing application code.
 */
function db(): PDO
{
    static $pdo = null;

    if ($pdo instanceof PDO) {
        return $pdo;
    }

    $host = getenv('DB_HOST') ?: '127.0.0.1';
    $port = getenv('DB_PORT') ?: '3306';
    $name = getenv('DB_NAME') ?: 'task_manager';
    $user = getenv('DB_USER') ?: 'root';
    $password = getenv('DB_PASSWORD');
    $password = $password === false ? '' : $password;

    $dsn = sprintf(
        'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
        $host,
        $port,
        $name
    );

    try {
        $pdo = new PDO($dsn, $user, $password, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    } catch (PDOException $exception) {
        // Keep connection details out of the browser. The full error goes to
        // the PHP/server log, where an operator can investigate it.
        error_log('Task Manager database connection failed: ' . $exception->getMessage());
        throw new RuntimeException('The application cannot connect to its database. Check the database service and configuration.');
    }

    return $pdo;
}
