-- Keeps every block membership: an ID stays in each block it was assigned to, so every candidate
-- pair from blocking shares at least one block and reaches similarity scoring. (Keeping each ID only
-- in its lowest-rnk block split ~20% of candidate pairs.) An ID can therefore appear in several blocks;
-- ml_prob_ai_signal.dig scopes IDs to their block before calling pidu (sql/pidu_input_scoped.sql).
-- Blocks larger than ${max_ids_per_block} are split into sub-blocks of that size (pairs that land in
-- different sub-blocks of one block are only compared if they also share another block).
WITH members AS (
    SELECT
        block_key,
        ${id_col},
        ${td.last_results.column_list},
        ROW_NUMBER() OVER (
            PARTITION BY block_key, ${id_col}
            ORDER BY rnk ASC
        ) AS dup_num
    FROM ${blocking_table}
),
deduplicated_blocks AS (
    SELECT
        block_key,
        ${id_col},
        ${td.last_results.column_list}
    FROM members
    WHERE dup_num = 1
),
sized_blocks AS (
    SELECT
        block_key,
        ${id_col},
        ${td.last_results.column_list},
        COUNT(*) OVER (PARTITION BY block_key) AS block_size,
        ROW_NUMBER() OVER (PARTITION BY block_key ORDER BY ${id_col}) AS block_position
    FROM deduplicated_blocks
),
split_large_blocks AS (
    SELECT
        CASE
            WHEN block_size <= ${max_ids_per_block} THEN block_key
            ELSE block_key || '_' || CAST(CAST(CEILING(CAST(block_position AS DOUBLE) / ${max_ids_per_block}) AS BIGINT) AS VARCHAR)
        END AS new_block_key,
        ${id_col},
        ${td.last_results.column_list}
    FROM sized_blocks
)
SELECT
    new_block_key AS block_key,
    ${id_col},
    ${td.last_results.column_list},
    RANK() OVER (ORDER BY new_block_key) AS rnk
FROM split_large_blocks
