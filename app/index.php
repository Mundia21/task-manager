<?php
declare(strict_types=1);

session_set_cookie_params([
    'httponly' => true,
    'secure' => isset($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
    'samesite' => 'Lax',
]);
session_start();

require_once __DIR__ . '/db.php';

function escape(string|null $value): string
{
    return htmlspecialchars($value ?? '', ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function redirectHome(): never
{
    header('Location: index.php');
    exit;
}

if (empty($_SESSION['csrf_token'])) {
    $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
}

$errorMessage = '';
$successMessage = $_SESSION['flash_success'] ?? '';
unset($_SESSION['flash_success']);

try {
    $pdo = db();

    if ($_SERVER['REQUEST_METHOD'] === 'POST') {
        $submittedToken = $_POST['csrf_token'] ?? '';
        if (!is_string($submittedToken) || !hash_equals($_SESSION['csrf_token'], $submittedToken)) {
            http_response_code(403);
            throw new RuntimeException('Your form session expired. Refresh the page and try again.');
        }

        $action = $_POST['action'] ?? '';

        if ($action === 'create') {
            $title = trim((string) ($_POST['title'] ?? ''));
            $description = trim((string) ($_POST['description'] ?? ''));

            if ($title === '') {
                throw new RuntimeException('Please enter a task title.');
            }
            if (strlen($title) > 255) {
                throw new RuntimeException('The task title must be 255 bytes or fewer.');
            }
            if (strlen($description) > 5000) {
                throw new RuntimeException('The description must be 5,000 bytes or fewer.');
            }

            $statement = $pdo->prepare(
                'INSERT INTO tasks (title, description) VALUES (:title, :description)'
            );
            $statement->execute([
                ':title' => $title,
                ':description' => $description !== '' ? $description : null,
            ]);

            $_SESSION['flash_success'] = 'Your task has been added.';
            redirectHome();
        }

        if ($action === 'toggle') {
            $taskId = filter_input(INPUT_POST, 'task_id', FILTER_VALIDATE_INT);
            if (!$taskId || $taskId < 1) {
                throw new RuntimeException('Invalid task selected.');
            }

            $statement = $pdo->prepare(
                'UPDATE tasks SET completed = NOT completed WHERE id = :id'
            );
            $statement->execute([':id' => $taskId]);

            $_SESSION['flash_success'] = 'Task status updated.';
            redirectHome();
        }

        if ($action === 'delete') {
            $taskId = filter_input(INPUT_POST, 'task_id', FILTER_VALIDATE_INT);
            if (!$taskId || $taskId < 1) {
                throw new RuntimeException('Invalid task selected.');
            }

            $statement = $pdo->prepare('DELETE FROM tasks WHERE id = :id');
            $statement->execute([':id' => $taskId]);

            $_SESSION['flash_success'] = 'Task deleted.';
            redirectHome();
        }

        throw new RuntimeException('Unknown request. Please try again.');
    }

    $tasks = $pdo->query(
        'SELECT id, title, description, completed, created_at
         FROM tasks
         ORDER BY completed ASC, created_at DESC, id DESC'
    )->fetchAll();

    $totalTasks = count($tasks);
    $completedTasks = count(array_filter($tasks, static fn (array $task): bool => (bool) $task['completed']));
    $openTasks = $totalTasks - $completedTasks;
} catch (Throwable $exception) {
    if ($exception instanceof RuntimeException) {
        $errorMessage = $exception->getMessage();
    } else {
        error_log('Task Manager request failed: ' . $exception->getMessage());
        $errorMessage = 'Something went wrong while loading the application. Check the PHP error log for details.';
    }

    $tasks = $tasks ?? [];
    $totalTasks = $totalTasks ?? 0;
    $completedTasks = $completedTasks ?? 0;
    $openTasks = $openTasks ?? 0;
}
?>
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="description" content="A simple task manager built with PHP and MySQL.">
    <title>Task Manager</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
    <main class="page-shell">
        <header class="topbar">
            <a class="brand" href="index.php" aria-label="Task Manager home">
                <span class="brand-mark" aria-hidden="true">✓</span>
                <span>Task Manager</span>
            </a>
            <span class="topbar-label">PERSONAL WORKSPACE</span>
        </header>

        <section class="intro">
            <p class="eyebrow">STAY ORGANIZED</p>
            <h1>Make today <span>count.</span></h1>
            <p class="intro-copy">Keep your priorities in one place. Add a task, track your progress, and get things done.</p>
        </section>

        <section class="stats" aria-label="Task summary">
            <article class="stat-card">
                <span class="stat-label">All tasks</span>
                <strong><?= $totalTasks ?></strong>
            </article>
            <article class="stat-card">
                <span class="stat-label">To do</span>
                <strong><?= $openTasks ?></strong>
            </article>
            <article class="stat-card">
                <span class="stat-label">Completed</span>
                <strong><?= $completedTasks ?></strong>
            </article>
        </section>

        <?php if ($successMessage !== ''): ?>
            <div class="notice notice-success" role="status"><?= escape($successMessage) ?></div>
        <?php endif; ?>

        <?php if ($errorMessage !== ''): ?>
            <div class="notice notice-error" role="alert"><?= escape($errorMessage) ?></div>
        <?php endif; ?>

        <section class="content-grid">
            <section class="panel add-panel" aria-labelledby="add-heading">
                <div class="panel-heading">
                    <div>
                        <p class="eyebrow">NEW ITEM</p>
                        <h2 id="add-heading">Add a task</h2>
                    </div>
                    <span class="heading-icon" aria-hidden="true">＋</span>
                </div>

                <form method="post" action="index.php" class="task-form">
                    <input type="hidden" name="csrf_token" value="<?= escape($_SESSION['csrf_token']) ?>">
                    <input type="hidden" name="action" value="create">

                    <label for="title">Task title <span class="required">*</span></label>
                    <input
                        id="title"
                        name="title"
                        type="text"
                        maxlength="255"
                        placeholder="e.g. Prepare project documentation"
                        required
                    >

                    <label for="description">Description <span class="optional">(optional)</span></label>
                    <textarea
                        id="description"
                        name="description"
                        rows="4"
                        maxlength="5000"
                        placeholder="Add a few details to help you remember..."
                    ></textarea>

                    <button class="button button-primary" type="submit">Add task <span aria-hidden="true">＋</span></button>
                </form>
            </section>

            <section class="panel list-panel" aria-labelledby="tasks-heading">
                <div class="panel-heading list-heading">
                    <div>
                        <p class="eyebrow">YOUR WORK</p>
                        <h2 id="tasks-heading">Your tasks <span class="count-pill"><?= $totalTasks ?></span></h2>
                    </div>
                </div>

                <?php if (count($tasks) === 0): ?>
                    <div class="empty-state">
                        <span class="empty-icon" aria-hidden="true">☷</span>
                        <h3>Nothing on your list yet</h3>
                        <p>Add your first task using the form. It will appear here.</p>
                    </div>
                <?php else: ?>
                    <div class="task-list">
                        <?php foreach ($tasks as $task): ?>
                            <article class="task-item <?= (bool) $task['completed'] ? 'is-complete' : '' ?>">
                                <form method="post" action="index.php" class="task-toggle-form">
                                    <input type="hidden" name="csrf_token" value="<?= escape($_SESSION['csrf_token']) ?>">
                                    <input type="hidden" name="action" value="toggle">
                                    <input type="hidden" name="task_id" value="<?= (int) $task['id'] ?>">
                                    <button
                                        class="check-button"
                                        type="submit"
                                        aria-label="<?= (bool) $task['completed'] ? 'Mark task as not completed' : 'Mark task as completed' ?>"
                                        title="<?= (bool) $task['completed'] ? 'Mark as to do' : 'Mark as completed' ?>"
                                    ><?= (bool) $task['completed'] ? '✓' : '' ?></button>
                                </form>

                                <div class="task-details">
                                    <h3><?= escape($task['title']) ?></h3>
                                    <?php if (!empty($task['description'])): ?>
                                        <p><?= nl2br(escape($task['description'])) ?></p>
                                    <?php endif; ?>
                                    <span class="task-date">Added <?= escape(date('M j, Y', strtotime((string) $task['created_at']))) ?></span>
                                </div>

                                <form method="post" action="index.php" class="delete-form" onsubmit="return confirm('Delete this task?');">
                                    <input type="hidden" name="csrf_token" value="<?= escape($_SESSION['csrf_token']) ?>">
                                    <input type="hidden" name="action" value="delete">
                                    <input type="hidden" name="task_id" value="<?= (int) $task['id'] ?>">
                                    <button class="delete-button" type="submit" aria-label="Delete task" title="Delete task">×</button>
                                </form>
                            </article>
                        <?php endforeach; ?>
                    </div>
                <?php endif; ?>
            </section>
        </section>

        <footer class="footer">
            <span>Task Manager</span>
            <span>Built with PHP &amp; MySQL</span>
        </footer>
    </main>
</body>
</html>
