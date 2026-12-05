# Блок 3: индексы и EXPLAIN

Планы получены на PostgreSQL 17.12 с данными из `0_db`. До и после создания индексов выполнен `VACUUM ANALYZE operation`. Ниже приведены фрагменты `EXPLAIN (ANALYZE, BUFFERS)`.

## i01. История исходящих операций счёта

До создания индекса PostgreSQL сканировал всю таблицу параллельно и сортировал найденные операции.

```text
Gather Merge  (cost=9674.50..9674.97 rows=4 width=41) (actual time=18.034..20.768 rows=18 loops=1)
  ->  Sort  (cost=8674.47..8674.48 rows=2 width=41) (actual time=15.083..15.085 rows=6 loops=3)
        Sort Key: created_at
        ->  Parallel Seq Scan on operation  (cost=0.00..8674.46 rows=2 width=41) (actual time=3.698..15.007 rows=6 loops=3)
Execution Time: 20.805 ms
```

После создания индекса экземпляр PostgreSQL выбрал `Bitmap Index Scan` и прочитал 18 страниц таблицы. Сортировка по времени сохранилась, поскольку bitmap-сканирование читает строки в порядке страниц.

```text
Sort  (cost=28.06..28.07 rows=6 width=41) (actual time=0.143..0.145 rows=18 loops=1)
  ->  Bitmap Heap Scan on operation  (cost=4.50..27.98 rows=6 width=41) (actual time=0.106..0.134 rows=18 loops=1)
        Heap Blocks: exact=18
        ->  Bitmap Index Scan on operation_sender_created_idx  (cost=0.00..4.50 rows=6 width=0) (actual time=0.095..0.096 rows=18 loops=1)
Execution Time: 0.164 ms
```

В B-tree `operation_sender_created_idx` первым идёт `from_account_id`, поскольку запрос задаёт один конкретный счёт. Внутри его записей индекс ограничивает поиск диапазоном по второму ключу `created_at`.

## i02. Сумма исходящих операций счёта

```text
Aggregate  (cost=9674.57..9674.58 rows=1 width=32) (actual time=14.631..16.996 rows=1 loops=1)
  ->  Gather  (cost=1000.00..9674.56 rows=1 width=7) (actual time=13.375..16.977 rows=2 loops=1)
        ->  Parallel Seq Scan on operation  (cost=0.00..8674.46 rows=1 width=7) (actual time=11.405..11.955 rows=1 loops=3)
Execution Time: 17.024 ms
```

```text
Aggregate  (cost=4.45..4.46 rows=1 width=32) (actual time=0.017..0.018 rows=1 loops=1)
  ->  Index Only Scan using operation_sender_created_idx on operation  (cost=0.42..4.45 rows=1 width=7) (actual time=0.009..0.010 rows=2 loops=1)
        Heap Fetches: 0
Execution Time: 0.032 ms
```

Фильтр по одному счёту и диапазону времени использует тот же порядок ключей, что и i01. `INCLUDE (amount)` хранит сумму в индексе, не делая её ключом поиска. После `VACUUM` индексное сканирование прочитало обе подходящие суммы без обращений к строкам таблицы.

## i03. Очередь операций

```text
Gather Merge  (cost=8655.80..8848.55 rows=1652 width=40) (actual time=14.720..17.098 rows=2118 loops=1)
  ->  Sort  (cost=7655.78..7657.85 rows=826 width=40) (actual time=12.290..12.333 rows=706 loops=3)
        ->  Parallel Seq Scan on operation  (cost=0.00..7615.76 rows=826 width=40) (actual time=0.165..12.079 rows=706 loops=3)
Execution Time: 17.263 ms
```

```text
Index Scan using operation_pending_created_idx on operation  (cost=0.28..84.75 rows=1965 width=40) (actual time=0.027..1.628 rows=2118 loops=1)
Execution Time: 1.734 ms
```

Частичный B-tree `operation_pending_created_idx` содержит только строки со статусом `pending`. Это 2 118 из 508 178 операций. Единственный ключ `created_at` позволяет прочитать очередь от старых операций к новым без отдельной сортировки.

## i04. Дневные итоги переводов за ноябрь

Для этого запроса подходит небольшой BRIN по `created_at`. Исходные операции вставляются по времени, поэтому минимальная и максимальная даты для каждой группы из 32 страниц позволяют пропустить большую часть таблицы. PostgreSQL перепроверяет даты в выбранных страницах, фильтрует вид операции и агрегирует 41 006 переводов. Индекс занимает 24 КиБ. Число буферных обращений в части выполнения сократилось с 5 043 до 430, а выигрыш во времени на прогретой базе оказался скромнее, поскольку группировка и сортировка остаются.

```text
Finalize GroupAggregate  (cost=10738.92..15360.12 rows=35375 width=44) (actual time=19.133..21.381 rows=30 loops=1)
  Buffers: shared hit=5043
                    ->  Parallel Seq Scan on operation  (cost=0.00..8711.54 rows=14829 width=11) (actual time=10.356..12.630 rows=13669 loops=3)
Execution Time: 21.414 ms
```

```text
GroupAggregate  (cost=8621.83..9524.72 rows=36043 width=44) (actual time=13.710..19.650 rows=30 loops=1)
  Buffers: shared hit=430
        ->  Bitmap Heap Scan on operation  (cost=21.17..5878.83 rows=36224 width=11) (actual time=0.199..8.611 rows=41006 loops=1)
              Heap Blocks: lossy=425
              ->  Bitmap Index Scan on operation_created_brin_idx  (cost=0.00..12.11 rows=45606 width=0) (actual time=0.056..0.058 rows=4250 loops=1)
Execution Time: 19.686 ms
```

## Построение индексов на рабочей базе

Обычный `CREATE INDEX` блокирует запись в таблицу на время построения индекса. `CREATE INDEX CONCURRENTLY` позволяет продолжать вставки, обновления и удаления, но сканирует таблицу дважды и может дольше ждать завершения других транзакций. Команда выполняется вне явного блока транзакции. Лишний индекс занимает место, а обслуживание его записей при изменении таблицы добавляет работу, обращения к диску и записи в WAL.
