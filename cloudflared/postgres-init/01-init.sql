-- =============================================
-- Sample PostgreSQL initialization script
-- =============================================
-- This script runs automatically on first container start.
-- Modify or remove this file as needed.

-- Example: Create an additional user and database
-- CREATE USER app_user WITH PASSWORD 'app_password';
-- CREATE DATABASE app_db OWNER app_user;

-- Example: Grant privileges
-- GRANT ALL PRIVILEGES ON DATABASE app_db TO app_user;

-- Example: Create a test table
-- CREATE TABLE IF NOT EXISTS public.test_table (
--     id SERIAL PRIMARY KEY,
--     name VARCHAR(100) NOT NULL,
--     created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
-- );