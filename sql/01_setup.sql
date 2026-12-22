/* Creates a tiny database with fake data, a column DENY and dynamic data masks.
   Needs SQL Server 2025 and a sysadmin login. Reads the password from the MirrorPassword variable (see README).
   Stops if the database already exists, so it never overwrites anything. */
:on error exit
USE master;
IF DB_ID('mirror_smoke') IS NOT NULL
    THROW 50000, 'Database mirror_smoke already exists. This script does not overwrite it.', 1;
CREATE DATABASE mirror_smoke;
GO
IF SUSER_ID('fabric_mirror') IS NULL
    CREATE LOGIN fabric_mirror WITH PASSWORD = '$(MirrorPassword)', CHECK_POLICY = ON;
GO
USE mirror_smoke;
GO
-- Test 1: column restriction. cpf (the Brazilian tax ID) and salary are denied to the mirroring user.
CREATE TABLE dbo.customer_restricted (
    customer_id int NOT NULL CONSTRAINT pk_customer_restricted PRIMARY KEY,
    full_name   nvarchar(100) NOT NULL,
    city        nvarchar(60)  NOT NULL,
    cpf         char(11)      NOT NULL,
    salary      decimal(12,2) NOT NULL
);
-- Test 2: dynamic data masking. email, cpf and salary are masked for users without UNMASK.
CREATE TABLE dbo.customer_masked (
    customer_id int NOT NULL CONSTRAINT pk_customer_masked PRIMARY KEY,
    full_name   nvarchar(100) NOT NULL,
    email       nvarchar(120) MASKED WITH (FUNCTION = 'email()') NOT NULL,
    cpf         char(11)      MASKED WITH (FUNCTION = 'partial(0,"XXXXXXX",4)') NOT NULL,
    salary      decimal(12,2) MASKED WITH (FUNCTION = 'default()') NOT NULL
);
INSERT dbo.customer_restricted VALUES
 (1, N'Ana Teste',    N'Sao Paulo',      '11122233344', 8500.00),
 (2, N'Bruno Teste',  N'Rio de Janeiro', '22233344455', 12300.50),
 (3, N'Carla Teste',  N'Curitiba',       '33344455566', 5400.00);
INSERT dbo.customer_masked VALUES
 (1, N'Ana Teste',   N'ana.teste@example.com',   '11122233344', 8500.00),
 (2, N'Bruno Teste', N'bruno.teste@example.com', '22233344455', 12300.50),
 (3, N'Carla Teste', N'carla.teste@example.com', '33344455566', 5400.00);
GO
-- Mirroring user with the permissions documented for SQL Server 2025, and no UNMASK.
CREATE USER fabric_mirror FOR LOGIN fabric_mirror;
GRANT SELECT, ALTER ANY EXTERNAL MIRROR, VIEW DATABASE PERFORMANCE STATE, VIEW DATABASE SECURITY STATE TO fabric_mirror;
DENY SELECT ON dbo.customer_restricted (cpf, salary) TO fabric_mirror;
GO
