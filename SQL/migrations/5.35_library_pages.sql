-- Select the game database before running this file.
-- If it contains several game table pairs, set @library_migration_prefix to FEEDBACK_TABLEPREFIX first.
-- Use an empty string for unprefixed tables. Leave the variable unset to detect a single pair.

SELECT COUNT(*), MIN(books.TABLE_NAME), MIN(revisions.TABLE_NAME)
INTO @library_535_table_pairs, @library_535_books, @library_535_revisions
FROM information_schema.TABLES AS books
JOIN information_schema.TABLES AS revisions
	ON CAST(revisions.TABLE_SCHEMA AS BINARY) = CAST(books.TABLE_SCHEMA AS BINARY)
	AND CAST(revisions.TABLE_NAME AS BINARY)
		= CAST(CONCAT(LEFT(books.TABLE_NAME, CHAR_LENGTH(books.TABLE_NAME) - 7), 'schema_revision') AS BINARY)
	AND revisions.TABLE_TYPE = 'BASE TABLE'
WHERE CAST(books.TABLE_SCHEMA AS BINARY) = CAST(DATABASE() AS BINARY)
	AND books.TABLE_TYPE = 'BASE TABLE'
	AND CAST(RIGHT(books.TABLE_NAME, 7) AS BINARY) = 'library'
	AND (
		@library_migration_prefix IS NULL
		OR IF(@@lower_case_table_names = 0,
			CAST(books.TABLE_NAME AS BINARY) = CAST(CONCAT(@library_migration_prefix, 'library') AS BINARY),
			LOWER(books.TABLE_NAME) = LOWER(CONCAT(@library_migration_prefix, 'library')))
	);

SET @library_535_books_ident = CONCAT('`', REPLACE(@library_535_books, '`', '``'), '`');
SET @library_535_revisions_ident = CONCAT('`', REPLACE(@library_535_revisions, '`', '``'), '`');
SET @library_535_current = NULL;
SET @library_535_sql = IF(@library_535_table_pairs = 1,
	CONCAT('SELECT MAX(major * 256 + minor) INTO @library_535_current FROM ', @library_535_revisions_ident),
	'DO 0');
PREPARE library_535_read_version FROM @library_535_sql;
EXECUTE library_535_read_version;
SET @library_535_before = @library_535_current;

SELECT COUNT(*) INTO @library_535_had_pages
FROM information_schema.COLUMNS
WHERE CAST(TABLE_SCHEMA AS BINARY) = CAST(DATABASE() AS BINARY)
	AND CAST(TABLE_NAME AS BINARY) = CAST(@library_535_books AS BINARY)
	AND COLUMN_NAME = 'pages';

SET @library_535_sql = IF(@library_535_before IN (5 * 256 + 34, 5 * 256 + 35) AND @library_535_had_pages = 0,
	CONCAT('ALTER TABLE ', @library_535_books_ident, ' ADD COLUMN `pages` MEDIUMTEXT DEFAULT NULL'),
	'DO 0');
PREPARE library_535_add_pages FROM @library_535_sql;
EXECUTE library_535_add_pages;
DEALLOCATE PREPARE library_535_add_pages;

SELECT COUNT(*) INTO @library_535_pages_ready
FROM information_schema.COLUMNS
WHERE CAST(TABLE_SCHEMA AS BINARY) = CAST(DATABASE() AS BINARY)
	AND CAST(TABLE_NAME AS BINARY) = CAST(@library_535_books AS BINARY)
	AND COLUMN_NAME = 'pages'
	AND DATA_TYPE = 'mediumtext'
	AND IS_NULLABLE = 'YES';

SET @library_535_sql = IF(@library_535_before = 5 * 256 + 34 AND @library_535_pages_ready = 1,
	CONCAT('INSERT INTO ', @library_535_revisions_ident, ' (`major`, `minor`) ',
		'SELECT 5, 35 WHERE (SELECT MAX(major * 256 + minor) FROM ', @library_535_revisions_ident, ') = 5 * 256 + 34'),
	'DO 0');
PREPARE library_535_record_version FROM @library_535_sql;
EXECUTE library_535_record_version;
DEALLOCATE PREPARE library_535_record_version;

SET @library_535_current = NULL;
EXECUTE library_535_read_version;
DEALLOCATE PREPARE library_535_read_version;

SELECT CASE
	WHEN DATABASE() IS NULL THEN 'Skipped: select the game database first.'
	WHEN @library_535_table_pairs <> 1 THEN 'Skipped: expected one library and schema_revision table pair. Check FEEDBACK_TABLEPREFIX.'
	WHEN @library_535_before IS NULL OR @library_535_before < 5 * 256 + 34 THEN 'Skipped: apply the migrations through 5.34 first.'
	WHEN @library_535_pages_ready <> 1 THEN 'Incomplete: pages must be a nullable MEDIUMTEXT column.'
	WHEN @library_535_current IS NULL OR @library_535_current < 5 * 256 + 35 THEN 'Incomplete: schema revision 5.35 was not recorded.'
	WHEN @library_535_before = 5 * 256 + 34 THEN 'Library migration 5.35 applied.'
	WHEN @library_535_before = 5 * 256 + 35 AND @library_535_had_pages = 0 THEN 'Restored the missing pages column on schema 5.35.'
	ELSE 'Library migration 5.35 already applied.'
END AS migration_status;
