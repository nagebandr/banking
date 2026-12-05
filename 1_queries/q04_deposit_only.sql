-- q04. Клиенты только со вкладами или только с закрытыми счетами
--
-- Клиенты двух групп в одном списке: (1) у клиента есть вклад (любого статуса)
-- и нет ни одного текущего счёта (любого статуса); (2) все счета клиента
-- закрыты (status = 'closed'). Каждый клиент выводится один раз, даже если
-- подходит под обе группы.
--
-- Колонки (строго в этом порядке): client_id, full_name
-- Сортировка: client_id
--
-- Один оператор SELECT (или WITH … SELECT), без точки с запятой внутри.
-- Колонки — ровно с этими именами и в этом порядке, сортировка — как указано.
-- «Сегодня» — 2026-12-01. CURRENT_DATE, NOW() и CURRENT_TIMESTAMP запрещены:
-- даты пишите явно.
--
SELECT c.id AS client_id, c.full_name
FROM client AS c
JOIN account AS a ON a.client_id = c.id
GROUP BY c.id, c.full_name
HAVING BOOL_AND(a.kind = 'deposit') OR BOOL_AND(a.status = 'closed')
ORDER BY client_id;
