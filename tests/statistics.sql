-- 1. Отдельно видны частота, общая стоимость и время одного запуска. Без текста и параметров.
SELECT queryid, calls, round(total_exec_time::numeric,2) AS total_ms,
       round(mean_exec_time::numeric,2) AS mean_ms, rows
FROM public.pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname=current_database())
ORDER BY total_exec_time DESC LIMIT 10;

-- 2. Сравниваем чтения и изменения таблиц с числом живых и мёртвых версий.
SELECT relname, seq_scan, idx_scan, n_tup_ins, n_tup_upd, n_tup_del, n_live_tup, n_dead_tup
FROM pg_stat_user_tables WHERE schemaname='public' ORDER BY n_live_tup DESC, relname;

-- 3. Сколько раз выбирался индекс и сколько записей он отдал.
SELECT relname, indexrelname, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes WHERE schemaname='public' ORDER BY idx_scan DESC, indexrelname;

-- 4. Объём самой таблицы и общий размер с индексами, TOAST и служебными страницами.
SELECT relname, pg_size_pretty(pg_relation_size(relid)) AS heap,
       pg_size_pretty(pg_total_relation_size(relid)) AS total
FROM pg_statio_user_tables WHERE schemaname='public' ORDER BY pg_total_relation_size(relid) DESC;
