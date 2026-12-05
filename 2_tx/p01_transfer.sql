-- p01. Процедура transfer(p_from_number TEXT, p_to_number TEXT, p_amount NUMERIC)
--
-- Перевод суммы p_amount со счёта с номером p_from_number на счёт с номером p_to_number.
--
-- Ошибки — RAISE EXCEPTION … USING ERRCODE = '<код>':
--   BA001 — сумма <= 0 или перевод на тот же счёт;
--   BA002 — счёт не найден или закрыт;
--   BA003 — недостаточно средств.
--
-- Требования:
--   - обе строки account блокируются SELECT … FOR UPDATE в порядке возрастания id
--     (сначала счёт с меньшим id, потом с большим — независимо от того, откуда
--     и куда перевод);
--   - статус и остаток проверяются уже после блокировки;
--   - успешный перевод уменьшает остаток отправителя, увеличивает остаток
--     получателя и добавляет в operation строку kind = 'transfer', status = 'done'
--     (created_at не передавайте — его ставит DEFAULT);
--   - при любой ошибке ничего не меняется;
--   - без COMMIT и ROLLBACK внутри: транзакцией управляет вызывающий.
--
-- Пример вызова: CALL transfer('40817810000000000001', '40817810000000000002', 100.00)
--
CREATE OR REPLACE PROCEDURE transfer(p_from_number TEXT, p_to_number TEXT, p_amount NUMERIC)
LANGUAGE plpgsql
AS $$
DECLARE
    v_account account%ROWTYPE;
    v_from account%ROWTYPE;
    v_to account%ROWTYPE;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 OR p_amount >= 'Infinity'::numeric
       OR p_amount <> ROUND(p_amount, 2) OR p_from_number = p_to_number THEN
        RAISE EXCEPTION 'Некорректная сумма или перевод на тот же счёт'
            USING ERRCODE = 'BA001';
    END IF;

    FOR v_account IN
        SELECT a.*
        FROM account AS a
        WHERE a.number IN (p_from_number::bpchar, p_to_number::bpchar)
        ORDER BY a.id
        FOR UPDATE
    LOOP
        IF v_account.number::text = p_from_number THEN
            v_from := v_account;
        ELSIF v_account.number::text = p_to_number THEN
            v_to := v_account;
        END IF;
    END LOOP;

    IF v_from.id IS NULL OR v_to.id IS NULL
       OR v_from.status = 'closed' OR v_to.status = 'closed' THEN
        RAISE EXCEPTION 'Один из счетов не найден или закрыт'
            USING ERRCODE = 'BA002';
    END IF;

    IF v_from.balance < p_amount THEN
        RAISE EXCEPTION 'Недостаточно средств на счёте отправителя'
            USING ERRCODE = 'BA003';
    END IF;

    UPDATE account SET balance = balance - p_amount WHERE id = v_from.id;
    UPDATE account SET balance = balance + p_amount WHERE id = v_to.id;

    INSERT INTO operation (kind, from_account_id, to_account_id, amount, status)
    VALUES ('transfer', v_from.id, v_to.id, p_amount, 'done');
END;
$$;
