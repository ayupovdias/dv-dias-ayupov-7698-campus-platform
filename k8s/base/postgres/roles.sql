\set ON_ERROR_STOP on
\set admin_pw `cat /run/secrets/db/admin-password`
\set rw_pw `cat /run/secrets/db/app-rw-password`
\set ro_pw `cat /run/secrets/db/app-ro-password`

SET password_encryption = 'scram-sha-256';

CREATE ROLE admin LOGIN PASSWORD :'admin_pw';
CREATE ROLE app_rw LOGIN PASSWORD :'rw_pw' CONNECTION LIMIT 50;
CREATE ROLE app_ro LOGIN PASSWORD :'ro_pw' CONNECTION LIMIT 10;

ALTER DATABASE campus OWNER TO admin;
REVOKE ALL ON DATABASE campus FROM PUBLIC;
GRANT CONNECT ON DATABASE campus TO app_rw, app_ro;

ALTER SCHEMA public OWNER TO admin;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app_rw, app_ro;

ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO app_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT SELECT ON TABLES TO app_ro;
