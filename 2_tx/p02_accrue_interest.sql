-- p02. Процедура accrue_interest(p_date DATE)
--
-- Начисление дневных процентов за дату p_date по всем активным вкладам
-- (kind = 'deposit', status = 'active').
--
-- Требования:
--   - сумма начисления: ROUND(balance * rate / 100 / 365, 2); если она 0 —
--     вклад пропускается;
--   - начисление увеличивает остаток вклада и добавляет в operation строку
--     kind = 'interest', status = 'done', to_account_id = вклад, interest_date = p_date;
--   - всё или ничего: при любой ошибке не меняется ни один счёт;
--   - повторный вызов на ту же дату ничего не начисляет и не падает с ошибкой;
--   - перед изменением вклады блокируются SELECT … ORDER BY id FOR UPDATE
--     (тот же порядок по id, что в transfer): процедура работает параллельно
--     с переводами без потери обновлений и без взаимных блокировок;
--   - без COMMIT и ROLLBACK внутри: транзакцией управляет вызывающий.
--
-- Пример вызова: CALL accrue_interest(DATE '2026-11-30')
--
CREATE OR REPLACE PROCEDURE accrue_interest(p_date DATE)
LANGUAGE plpgsql
AS $$
BEGIN
    WITH locked_deposits AS MATERIALIZED (
        SELECT id, ROUND(balance * rate / 100 / 365, 2) AS amount
        FROM account
        WHERE kind = 'deposit' AND status = 'active'
        ORDER BY id
        FOR UPDATE
    ),
    posted_interest AS (
        INSERT INTO operation (kind, to_account_id, amount, status, interest_date)
        SELECT 'interest', id, amount, 'done', p_date
        FROM locked_deposits
        WHERE amount > 0
        ON CONFLICT (to_account_id, interest_date) WHERE kind = 'interest'
        DO NOTHING
        RETURNING to_account_id, amount
    )
    UPDATE account AS a
    SET balance = a.balance + p.amount
    FROM posted_interest AS p
    WHERE a.id = p.to_account_id;
END;
$$;
