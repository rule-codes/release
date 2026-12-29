#if Command
    import ISO_9075_2
    import Release_Server

    extension Release.Server.Mover {
        static func tables(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            """
            SELECT c.oid, c.relname, format('%I.%I', n.nspname, c.relname) AS named, \
            (SELECT t.tgenabled FROM pg_trigger t WHERE t.tgrelid = c.oid AND t.tgname = '\(mark)') AS guard \
            FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace \
            WHERE n.nspname = \(literal(schema.name)) AND c.relkind IN ('r', 'p') AND NOT EXISTS \
            (SELECT FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e')
            """
        }

        static let mark = "release_frozen"

        static func literal(_ text: Swift.String) -> Swift.String {
            "'" + text.split(separator: "'", omittingEmptySubsequences: false).joined(separator: "''") + "'"
        }

        static func counting(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            """
            SELECT (SELECT count(*) FROM (\(tables(schema))) a), (SELECT count(*) FROM (\(tables(schema))) b WHERE guard = 'A'), \
            EXISTS (SELECT FROM pg_proc p WHERE p.pronamespace = s.oid AND p.proname = '\(mark)') \
            FROM pg_namespace s WHERE s.nspname = \(literal(schema.name))
            """
        }

        static func freezing(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            let refusal = """
                CREATE OR REPLACE FUNCTION \(schema.delimited).\(mark)() RETURNS trigger LANGUAGE plpgsql AS \
                'BEGIN RAISE EXCEPTION USING ERRCODE = ''read_only_sql_transaction'', MESSAGE = format(\
                ''the schema %I is frozen while it moves to another database: this write is refused, and reads go on'', TG_TABLE_SCHEMA); END'
                """
            return "DO "
                + literal(
                    """
                    DECLARE each record;
                    BEGIN
                    PERFORM set_config('lock_timeout', '60s', true);
                    EXECUTE \(literal(refusal));
                    FOR each IN SELECT * FROM (\(tables(schema))) a WHERE guard IS DISTINCT FROM 'A' ORDER BY relname LOOP
                    IF each.guard IS NULL THEN
                    EXECUTE format('CREATE TRIGGER \(mark) BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON %s FOR EACH STATEMENT EXECUTE FUNCTION %s.\(mark)()', each.named, \(literal(schema.delimited)));
                    END IF;
                    EXECUTE format('ALTER TABLE %s ENABLE ALWAYS TRIGGER \(mark)', each.named);
                    END LOOP;
                    END
                    """
                )
        }

        static func opening(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            "DO "
                + literal(
                    """
                    DECLARE each record;
                    BEGIN
                    PERFORM set_config('lock_timeout', '60s', true);
                    FOR each IN SELECT * FROM (\(tables(schema))) a WHERE guard <> 'D' ORDER BY relname LOOP
                    EXECUTE format('ALTER TABLE %s DISABLE TRIGGER \(mark)', each.named);
                    END LOOP;
                    END
                    """
                )
        }

        static func clearing(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            "DO "
                + literal(
                    """
                    DECLARE each record;
                    BEGIN
                    FOR each IN SELECT * FROM (\(tables(schema))) a WHERE guard IS NOT NULL ORDER BY relname LOOP
                    PERFORM set_config('lock_timeout', '2s', true);
                    EXECUTE format('DROP TRIGGER IF EXISTS \(mark) ON %s', each.named);
                    COMMIT;
                    END LOOP;
                    EXECUTE \(literal("DROP FUNCTION IF EXISTS \(schema.delimited).\(mark)()"));
                    END
                    """
                )
        }

        static func naming(_ old: ISO.`9075`.`2`.Identifier, in new: ISO.`9075`.`2`.Identifier) -> Swift.String {
            """
            SELECT p.oid::regprocedure FROM pg_proc p WHERE p.pronamespace = \(literal(new.delimited))::regnamespace \
            AND strpos(concat_ws(' ', p.prosrc, array_to_string(p.proconfig, ' ')), \(literal(old.name))) > 0 ORDER BY 1
            """
        }

        static func asked(_ statement: Swift.String, of name: Swift.String, giving columns: [Swift.String]) -> Swift.String {
            """
            xmltable('/table/row' PASSING query_to_xml(format(\(literal(statement)), \(name)), false, false, '') \
            COLUMNS \(columns.map { "\($0) text PATH '\($0)'" }.joined(separator: ", ")))
            """
        }

        static func plain(_ definition: Swift.String) -> Swift.String {
            #"translate(regexp_replace(\#(definition), '::(text|character varying|bpchar)(\[\])?', '', 'g'), '()', '')"#
        }

        static func listing(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            let rows = """
                SELECT count(*) AS n, md5(concat_ws(' ', coalesce(sum(('x' || left(h, 16))::bit(64)::bigint), 0), \
                coalesce(sum(('x' || right(h, 16))::bit(64)::bigint), 0))) AS d \
                FROM (SELECT md5(ROW(t.*)::text) AS h FROM ONLY %s t OFFSET 0) r
                """
            let next = "SELECT last_value::numeric + CASE WHEN is_called THEN %s ELSE 0 END AS v FROM %s"
            let settings = [
                ("search_path", schema.delimited), ("row_security", "off"), ("timezone", "'UTC'"), ("datestyle", "'ISO, YMD'"), ("intervalstyle", "'postgres'"),
                ("extra_float_digits", "3"), ("bytea_output", "'hex'"), ("lc_monetary", "'C'"), ("statement_timeout", "0"),
            ]
            return """
                BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY; \
                \(settings.map { "SET LOCAL \($0.0) = \($0.1); " }.joined())\
                WITH tables AS (\(tables(schema))), entries (kind, name, value) AS (\
                SELECT 'table', relname::text, x.n || ' rows, digest ' || x.d FROM tables, \(asked(rows, of: "named", giving: ["n", "d"])) x \
                UNION ALL SELECT 'sequence', c.relname, 'next ' || x.v FROM pg_class c JOIN pg_sequence s ON s.seqrelid = c.oid, \
                \(asked(next, of: "s.seqincrement, format('%s.%I', c.relnamespace::regnamespace, c.relname)", giving: ["v"])) x \
                WHERE c.relnamespace = \(literal(schema.delimited))::regnamespace \
                UNION ALL SELECT 'column', t.relname || '.' || a.attname, concat_ws(' ', row_number() OVER (PARTITION BY t.oid ORDER BY a.attnum), \
                format_type(a.atttypid, a.atttypmod), CASE WHEN a.attnotnull THEN 'not null' END, 'identity ' || nullif(a.attidentity::text, ''), \
                'generated ' || nullif(a.attgenerated::text, ''), 'default ' || \(plain("pg_get_expr(d.adbin, d.adrelid, true)"))) \
                FROM tables t JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum > 0 AND NOT a.attisdropped \
                LEFT JOIN pg_attrdef d ON d.adrelid = t.oid AND d.adnum = a.attnum \
                UNION ALL SELECT 'index', c.relname, \(plain("pg_get_indexdef(i.indexrelid, 0, true)")) \
                FROM tables t JOIN pg_index i ON i.indrelid = t.oid JOIN pg_class c ON c.oid = i.indexrelid \
                UNION ALL SELECT 'constraint', t.relname || '.' || k.conname, \(plain("pg_get_constraintdef(k.oid, true)")) \
                FROM tables t JOIN pg_constraint k ON k.conrelid = t.oid AND k.contype <> 'n' AND k.conparentid = 0 \
                UNION ALL SELECT 'migration', t.relname || ': ' || x.name, 'applied' \
                FROM (SELECT * FROM tables WHERE relname ILIKE '%migrations%' AND EXISTS \
                (SELECT FROM pg_attribute a WHERE a.attrelid = oid AND a.attname = 'name' AND NOT a.attisdropped) OFFSET 0) t, \
                \(asked("SELECT \"name\" FROM %s", of: "t.named", giving: ["name"])) x) \
                SELECT string_agg(concat_ws(chr(31), kind, name, value), chr(30) ORDER BY kind, name COLLATE "C", value COLLATE "C") FROM entries
                """
        }
    }
#endif
