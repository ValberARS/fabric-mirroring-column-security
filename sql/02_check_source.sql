/* What the mirroring login sees at the source. Expected: error 230 on cpf and salary, and masked values. Changes nothing. */
USE mirror_smoke;
EXECUTE AS LOGIN = 'fabric_mirror';
SELECT 'restricted, allowed columns' AS test, customer_id, full_name, city FROM dbo.customer_restricted;
BEGIN TRY
    SELECT 'restricted, denied columns' AS test, customer_id, cpf, salary FROM dbo.customer_restricted;
END TRY
BEGIN CATCH
    SELECT 'restricted, denied columns' AS test, ERROR_NUMBER() AS error_number, ERROR_MESSAGE() AS error_message;
END CATCH
SELECT 'masked' AS test, customer_id, full_name, email, cpf, salary FROM dbo.customer_masked;
REVERT;
