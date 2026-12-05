-- q02. Отделения со средним переводом выше среднего по банку
--
-- Отделения, в которых средняя сумма перевода выше средней суммы перевода по
-- всему банку. Отделение перевода — отделение клиента-отправителя (владельца
-- счёта from_account_id). Учитываются только переводы (kind = 'transfer') со
-- статусом done за весь период данных. avg_transfer — средняя сумма перевода
-- отделения, округлённая до 2 знаков; turnover_share — доля отделения в общей
-- сумме таких переводов банка в процентах (0–100), округлённая до 2 знаков.
--
-- Колонки (строго в этом порядке): branch_code, avg_transfer, turnover_share
-- Сортировка: avg_transfer по убыванию, branch_code
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
WITH branch_totals AS (
    SELECT c.branch_id, COUNT(*) AS transfers, SUM(o.amount) AS turnover
    FROM operation AS o
    JOIN account AS a ON a.id = o.from_account_id
    JOIN client AS c ON c.id = a.client_id
    WHERE o.kind = 'transfer' AND o.status = 'done'
    GROUP BY c.branch_id
),
bank_totals AS (
    SELECT SUM(transfers) AS transfers, SUM(turnover) AS turnover
    FROM branch_totals
)
SELECT b.code AS branch_code,
       ROUND(t.turnover / t.transfers, 2) AS avg_transfer,
       ROUND(100 * t.turnover / bank.turnover, 2) AS turnover_share
FROM branch_totals AS t
JOIN branch AS b ON b.id = t.branch_id
CROSS JOIN bank_totals AS bank
WHERE t.turnover * bank.transfers > bank.turnover * t.transfers
ORDER BY avg_transfer DESC, branch_code;
