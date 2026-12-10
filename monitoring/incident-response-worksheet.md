# Task 7 — Incident-response worksheet (complete this yourself)

Savannah asks you to write your incident-response procedures yourself. This is a blank planning worksheet, not a completed procedure. Replace each prompt with your own decisions and wording before submission.

## 1. Service and scope
- Which application components are in scope?
- Which EC2, Docker, Nginx, PHP and MySQL components are dependencies?

## 2. Detection and acknowledgement
- Which CloudWatch alarms can detect an incident?
- How will you acknowledge an alert and record when it arrived?
- What criteria will you use to assign severity and assess user impact?

## 3. Initial investigation
- Which dashboard widgets and metrics will you inspect first?
- Which CloudWatch log groups are relevant to the alert?
- Which EC2 commands will you use to check services and containers?
- How will you check the application and database health endpoint?

## 4. Mitigation and recovery decisions
- What safe mitigation options are available for each likely failure mode?
- When would you roll back a CodeDeploy release?
- Who is allowed to make the change, and what risks must be considered?
- How will you protect persistent MySQL data during recovery?

## 5. Communication and incident record
- Who needs to be informed and how often?
- Where will you record timestamps, observations, actions and outcomes?

## 6. Recovery verification
- Which metrics, logs and user-visible checks prove service recovery?
- How long will you observe the service before closing the incident?

## 7. Follow-up
- What evidence will you preserve?
- What was the likely cause?
- What corrective or preventive action should be tracked, by whom and by when?
