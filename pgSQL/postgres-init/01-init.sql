-- KiKAIWorks shared PostgreSQL init
-- Runs ONLY on the first start of a fresh data volume.
-- Creates the Mattermost application user and database.
-- Password is injected from Mattermost/.env at deploy time.

CREATE USER mmuser WITH PASSWORD 'PxtiX3XYZoUE_1RzZ6Fe-ay-zxdBbhyo';
CREATE DATABASE mattermost OWNER mmuser;
GRANT ALL PRIVILEGES ON DATABASE mattermost TO mmuser;

-- Kimai (time tracking)
CREATE USER kimai WITH PASSWORD 'igEcbnjEU_To_ZGu4ybUukXWmOZlE2bN';
CREATE DATABASE kimai OWNER kimai;
GRANT ALL PRIVILEGES ON DATABASE kimai TO kimai;

-- KKWS backend (website)
CREATE USER kkws WITH PASSWORD 'bMcQr5Y2tClzSroMWZMwRPFovNDJP-_y';
CREATE DATABASE "KKWS" OWNER kkws;
GRANT ALL PRIVILEGES ON DATABASE "KKWS" TO kkws;
