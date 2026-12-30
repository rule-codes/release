#if Command
    import ISO_9075_2
    import Release_Server

    extension Release.Server.Mover {
        static let halfway = ISO.`9075`.`2`.Identifier("release_halfway")

        static func arriving(_ schema: ISO.`9075`.`2`.Identifier) -> ISO.`9075`.`2`.Identifier { .init("release arriving \(schema.name)") }

        static func preparing() -> Swift.String {
            """
            DROP SCHEMA IF EXISTS \(halfway.delimited) CASCADE; CREATE SCHEMA \(halfway.delimited); \
            CREATE EXTENSION IF NOT EXISTS pgcrypto SCHEMA \(halfway.delimited); \
            CREATE TABLE \(halfway.delimited).pieces (n bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, landing text, body bytea); \
            CREATE TABLE \(halfway.delimited).landed (n bigint PRIMARY KEY)
            """
        }

        static func leaving(_ schema: ISO.`9075`.`2`.Identifier?) -> Swift.String {
            ([halfway] + [schema].compactMap { $0 }).map { "DROP SCHEMA IF EXISTS \($0.delimited) CASCADE" }.joined(separator: "; ")
        }

        static let crypto = "(SELECT extnamespace::regnamespace::text FROM pg_extension WHERE extname = 'pgcrypto')"

        static func cutting(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            let piece = """
                INSERT INTO \(halfway.delimited).pieces (landing, body) SELECT %L, %s.pgp_sym_encrypt(array_agg(r ORDER BY c)::text, 'piece', 'compress-algo=2, compress-level=9') \
                FROM (SELECT ctid AS c, ROW(t.*)::text AS r, sum(octet_length(ROW(t.*)::text)) OVER (ORDER BY ctid) / 4000000 AS g FROM ONLY %s t) s GROUP BY g ORDER BY g
                """
            let landing = """
                INSERT INTO %1$s (%2$s) OVERRIDING SYSTEM VALUE SELECT %3$s FROM \
                (SELECT x.r::%1$s AS r FROM unnest($1::text[]) WITH ORDINALITY AS x (r, n) ORDER BY x.n OFFSET 0) s
                """
            return "DO "
                + literal(
                    """
                    DECLARE each record;
                    BEGIN
                    PERFORM set_config('extra_float_digits', '3', true);
                    FOR each IN SELECT a.named, string_agg(quote_ident(c.attname), ', ' ORDER BY c.attnum) AS names, \
                    string_agg(format('(s.r).%I', c.attname), ', ' ORDER BY c.attnum) AS fields \
                    FROM (\(tables(schema))) a JOIN pg_attribute c ON c.attrelid = a.oid AND c.attnum > 0 AND NOT c.attisdropped AND c.attgenerated = '' \
                    GROUP BY a.named ORDER BY a.named LOOP
                    EXECUTE format(\(literal(piece)), format(\(literal(landing)), each.named, each.names, each.fields), \(crypto), each.named);
                    END LOOP;
                    END
                    """
                )
        }

        static func landing(_ number: Swift.String) -> Swift.String {
            "DO "
                + literal(
                    """
                    DECLARE each record; text_of text;
                    BEGIN
                    IF EXISTS (SELECT FROM \(halfway.delimited).landed WHERE n = \(number)) THEN RETURN; END IF;
                    SELECT * INTO STRICT each FROM pg_temp.piece;
                    EXECUTE format('SELECT %s.pgp_sym_decrypt($1, ''piece'')', \(crypto)) INTO text_of USING each.body;
                    EXECUTE each.landing USING text_of;
                    INSERT INTO \(halfway.delimited).landed VALUES (\(number));
                    END
                    """
                )
        }

        static func counters(_ schema: ISO.`9075`.`2`.Identifier) -> Swift.String {
            let next = "SELECT format('SELECT setval(%%L, %%s, %%L)', %L, last_value, is_called) AS v FROM %s"
            return """
                SELECT string_agg(x.v, '; ') FROM pg_class c JOIN pg_sequence s ON s.seqrelid = c.oid, \
                LATERAL (SELECT format('%I.%I', \(literal(schema.name)), c.relname) AS named) n, \
                \(asked(next, of: "n.named, n.named", giving: ["v"])) x \
                WHERE c.relnamespace = \(literal(schema.delimited))::regnamespace
                """
        }
    }
#endif
