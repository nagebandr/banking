-- q03. Топ-3 отправителя переводов в каждом отделении
--
-- Для каждого отделения — клиенты, занявшие первые три места по сумме
-- исходящих переводов за 2026 год (kind = 'transfer', status = 'done',
-- created_at в 2026 году; отделение — отделение клиента-отправителя).
-- total_sent — эта сумма, rank — место в отделении. Клиенты с одинаковой
-- суммой делят место, следующее место идёт сразу за ним (1, 2, 2, 3), поэтому
-- в отделении может быть больше трёх строк.
--
-- Колонки (строго в этом порядке): branch_code, client_id, total_sent, rank
-- Сортировка: branch_code, rank, client_id
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
WITH client_totals AS (
    SELECT c.branch_id, c.id AS client_id, SUM(o.amount) AS total_sent
    FROM operation AS o
    JOIN account AS a ON a.id = o.from_account_id
    JOIN client AS c ON c.id = a.client_id
    WHERE o.kind = 'transfer'
      AND o.status = 'done'
      AND o.created_at >= TIMESTAMP '2026-01-01'
      AND o.created_at <  TIMESTAMP '2027-01-01'
    GROUP BY c.branch_id, c.id
),
ranked AS (
    SELECT branch_id, client_id, total_sent,
           DENSE_RANK() OVER (PARTITION BY branch_id ORDER BY total_sent DESC) AS rank
    FROM client_totals
)
SELECT b.code AS branch_code, r.client_id, r.total_sent, r.rank
FROM ranked AS r
JOIN branch AS b ON b.id = r.branch_id
WHERE r.rank <= 3
ORDER BY branch_code, rank, client_id;
