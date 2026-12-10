-- Read-only investigation queries for SQL Server.
-- Connect to each relevant database as appropriate.
-- Replace @TableName / @SchemaName. These queries only read metadata.

DECLARE @SchemaName sysname = N'dbo';
DECLARE @TableName  sysname = N'YourTableName';

-- 0. Server version and database compatibility level
SELECT @@VERSION AS ServerVersion;
SELECT name, compatibility_level FROM sys.databases WHERE name = DB_NAME();

-- 1. Search tables by name
SELECT s.name AS SchemaName, t.name AS TableName, t.create_date, t.modify_date
FROM sys.tables t
INNER JOIN sys.schemas s ON t.schema_id = s.schema_id
WHERE t.name LIKE N'%' + @TableName + N'%'
ORDER BY s.name, t.name;

-- 2. Columns and data types (max_length is BYTES; /2 for nvarchar; -1 = MAX)
SELECT s.name AS SchemaName, t.name AS TableName, c.column_id, c.name AS ColumnName,
       ty.name AS DataType, c.max_length, c.precision, c.scale,
       c.is_nullable, c.is_identity, c.is_computed, dc.definition AS DefaultValue
FROM sys.tables t
INNER JOIN sys.schemas s ON t.schema_id = s.schema_id
INNER JOIN sys.columns c ON t.object_id = c.object_id
INNER JOIN sys.types ty ON c.user_type_id = ty.user_type_id
LEFT JOIN sys.default_constraints dc ON c.default_object_id = dc.object_id
WHERE s.name = @SchemaName AND t.name = @TableName
ORDER BY c.column_id;

-- 3. Primary keys
SELECT s.name AS SchemaName, t.name AS TableName, kc.name AS PrimaryKeyName,
       c.name AS ColumnName, ic.key_ordinal
FROM sys.key_constraints kc
INNER JOIN sys.tables t ON t.object_id = kc.parent_object_id
INNER JOIN sys.schemas s ON t.schema_id = s.schema_id
INNER JOIN sys.index_columns ic ON ic.object_id = t.object_id AND ic.index_id = kc.unique_index_id
INNER JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE kc.type = 'PK' AND t.name = @TableName
ORDER BY ic.key_ordinal;

-- 4. Foreign keys (outgoing from the table AND incoming to it)
SELECT fk.name AS ForeignKeyName,
       OBJECT_SCHEMA_NAME(fk.parent_object_id) AS SchemaName,
       OBJECT_NAME(fk.parent_object_id) AS TableName, pc.name AS ColumnName,
       OBJECT_SCHEMA_NAME(fk.referenced_object_id) AS ReferencedSchema,
       OBJECT_NAME(fk.referenced_object_id) AS ReferencedTable, rc.name AS ReferencedColumn,
       fk.delete_referential_action_desc AS OnDelete
FROM sys.foreign_keys fk
INNER JOIN sys.foreign_key_columns fkc ON fk.object_id = fkc.constraint_object_id
INNER JOIN sys.columns pc ON pc.object_id = fkc.parent_object_id AND pc.column_id = fkc.parent_column_id
INNER JOIN sys.columns rc ON rc.object_id = fkc.referenced_object_id AND rc.column_id = fkc.referenced_column_id
WHERE OBJECT_NAME(fk.parent_object_id) = @TableName
   OR OBJECT_NAME(fk.referenced_object_id) = @TableName;

-- 5. Indexes and included columns
SELECT s.name AS SchemaName, t.name AS TableName, i.name AS IndexName, i.type_desc,
       c.name AS ColumnName, ic.key_ordinal, ic.is_included_column,
       i.is_unique, i.is_primary_key, i.filter_definition
FROM sys.indexes i
INNER JOIN sys.tables t ON t.object_id = i.object_id
INNER JOIN sys.schemas s ON s.schema_id = t.schema_id
INNER JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
INNER JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE t.name = @TableName
ORDER BY i.name, ic.key_ordinal, ic.index_column_id;

-- 6. Table summary
EXEC sp_help N'dbo.YourTableName';   -- edit the schema and name; metadata only

-- 7. Check / unique constraints
SELECT cc.name AS CheckName, cc.definition FROM sys.check_constraints cc
WHERE cc.parent_object_id = OBJECT_ID(QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@TableName));

-- 8. Triggers on the table
SELECT tr.name, tr.is_disabled, OBJECT_DEFINITION(tr.object_id) AS Definition
FROM sys.triggers tr
WHERE tr.parent_id = OBJECT_ID(QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@TableName));

-- 9. Views / procedures / functions that reference the table
SELECT OBJECT_SCHEMA_NAME(d.referencing_id) AS RefSchema,
       OBJECT_NAME(d.referencing_id) AS RefObject, o.type_desc
FROM sys.sql_expression_dependencies d
INNER JOIN sys.objects o ON o.object_id = d.referencing_id
WHERE d.referenced_entity_name = @TableName;

-- 10. Row count and size (no business data returned)
SELECT SUM(ps.row_count) AS RowCount,
       SUM(ps.used_page_count) * 8 / 1024.0 AS UsedMB
FROM sys.dm_db_partition_stats ps
WHERE ps.object_id = OBJECT_ID(QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@TableName))
  AND ps.index_id IN (0, 1);

-- 11. Candidate IMPLICIT relationships: a column whose name equals another table's
--     single-column primary key name, with no physical foreign key on it.
--     Treat results as candidates only; confirm with joins/mappings in source code.
;WITH pk AS (
    SELECT t.object_id, s.name AS SchemaName, t.name AS TableName, c.name AS ColumnName
    FROM sys.key_constraints kc
    INNER JOIN sys.tables t ON t.object_id = kc.parent_object_id
    INNER JOIN sys.schemas s ON s.schema_id = t.schema_id
    INNER JOIN sys.index_columns ic ON ic.object_id = t.object_id AND ic.index_id = kc.unique_index_id
    INNER JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
    WHERE kc.type = 'PK'
      AND (SELECT COUNT(*) FROM sys.index_columns x
           WHERE x.object_id = t.object_id AND x.index_id = kc.unique_index_id) = 1
)
SELECT cs.name AS ChildSchema, ct.name AS ChildTable, cc.name AS ChildColumn,
       pk.SchemaName AS ParentSchema, pk.TableName AS ParentTable
FROM sys.tables ct
INNER JOIN sys.schemas cs ON cs.schema_id = ct.schema_id
INNER JOIN sys.columns cc ON cc.object_id = ct.object_id
INNER JOIN pk ON pk.ColumnName = cc.name AND pk.object_id <> ct.object_id
WHERE NOT EXISTS (SELECT 1 FROM sys.foreign_key_columns fkc
                  WHERE fkc.parent_object_id = ct.object_id AND fkc.parent_column_id = cc.column_id)
  AND (ct.name = @TableName OR pk.TableName = @TableName)
ORDER BY ChildTable, ChildColumn;
