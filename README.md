# Does Fabric mirroring respect column security in SQL Server?

**No.** I denied a login access to two columns and masked three others in SQL Server 2025, then used that same login to mirror the database to Microsoft Fabric. Every real value arrived in OneLake.

If you mirror a table with salaries, tax IDs or emails, treat those columns as readable in Fabric until you protect them there.

```mermaid
flowchart LR
    A[(SQL Server 2025<br/>DENY and masks)] -->|SELECT by the login| B[Error 230<br/>or masked values]
    A -->|Fabric mirroring<br/>same login| C[(OneLake<br/>real values)]
```

## Results

| Column | Protection in SQL Server | What the login sees in SQL Server | What arrived in Fabric |
|---|---|---|---|
| `customer_restricted.cpf` | `DENY SELECT` | Error 230 | `11122233344` |
| `customer_restricted.salary` | `DENY SELECT` | Error 230 | `8500.00` |
| `customer_masked.email` | Dynamic data masking | `aXXX@XXXX.com` | `ana.teste@example.com` |
| `customer_masked.cpf` | Dynamic data masking | `XXXXXXX3344` | `11122233344` |
| `customer_masked.salary` | Dynamic data masking | `0.00` | `8500.00` |

I also found that:

- **Later changes arrive too.** After the first snapshot I updated a denied salary and a masked email. Both new values reached Fabric in about a minute.
- **The setup screen has no column picker.** You choose tables, not columns.
- **The table preview can mislead you.** It kept loading for the table with the `DENY`, but the table was still mirrored.

All people and values are fictitious. `cpf` is the Brazilian tax ID.

## This is documented behaviour

Microsoft lists it as a limitation: column permissions, dynamic data masking and row-level security [are not carried over to OneLake](https://learn.microsoft.com/en-us/fabric/mirroring/sql-server-limitations#permissions-in-the-source-database), and you must [set up that security again in Fabric](https://learn.microsoft.com/en-us/fabric/mirroring/sql-server-security). This repository lets you see it happen, and check your own environment. I did not test row-level security.

## What to do instead

First ask one question: **is this data allowed to be stored in Fabric at all?**

**If it is not allowed**, keep it out before it lands:

1. Mirror only the tables with no sensitive columns.
2. Load the other tables with a pipeline or Copy job that reads only the allowed columns.
3. Or mirror a separate database that holds only the allowed columns.

**If it is allowed but only some people may see it**, protect it again in Fabric:

1. Use [OneLake security roles](https://learn.microsoft.com/en-us/fabric/onelake/security/table-column-row-security) with column-level security, or SQL permissions and masking on the SQL analytics endpoint. Which one applies depends on the [endpoint access mode](https://learn.microsoft.com/en-us/fabric/onelake/security/sql-analytics-endpoint-onelake-security).
2. Keep people who should not see the data out of the Admin, Member and Contributor workspace roles. OneLake security roles do not restrict them.
3. Set this up before you share the workspace, not after.

These options come from the Microsoft documentation and my own design practice. This test covers only what mirroring brings over.

## Run it yourself

You need SQL Server 2025 on Windows [prepared for Fabric mirroring](https://learn.microsoft.com/en-us/fabric/mirroring/sql-server-tutorial), a Fabric workspace, `sqlcmd`, Python, the Azure CLI and ODBC Driver 18. Use a test server. The commands are for PowerShell 7.

1. Create the test database and login. Choose a strong password with no single quotes.

   ```powershell
   $env:MirrorPassword = Read-Host "Password for fabric_mirror" -MaskInput
   sqlcmd -S localhost -E -C -i sql/01_setup.sql
   ```

2. Check what the login sees in SQL Server.

   ```powershell
   sqlcmd -S localhost -E -C -W -i sql/02_check_source.sql
   ```

3. In Fabric, create a mirrored database from `mirror_smoke`, sign in as `fabric_mirror` and select both tables. Wait until they show as replicating.

4. Check what arrived. Copy the server name from the SQL analytics endpoint settings.

   ```powershell
   pip install -r requirements.txt
   az login
   $env:FABRIC_SQL_ENDPOINT = "<your endpoint>.datawarehouse.fabric.microsoft.com"
   $env:FABRIC_DATABASE = "<your mirrored database>"
   python check_onelake.py
   ```

5. Change two protected values, wait a minute or two, and repeat step 4.

   ```powershell
   sqlcmd -S localhost -E -C -i sql/03_change_source.sql
   ```

6. When you finish, delete the mirrored database in Fabric. Then delete the `mirror_smoke` database and the `fabric_mirror` login in SQL Server Management Studio.

The check prints this after step 5:

```text
table                column  source  in Fabric  first value
customer_restricted  cpf     DENY    READABLE   11122233344
customer_restricted  salary  DENY    READABLE   9999.99
customer_masked      email   mask    READABLE   ana.nova@example.com
customer_masked      cpf     mask    READABLE   11122233344
customer_masked      salary  mask    READABLE   8500.00
```

It exits with 0 when nothing protected is readable, 1 when something is, and 2 when the check could not run.

## Test details

- First run on 15 December 2026, and read again with the same result on 22 December 2026.
- SQL Server 2025 RTM (17.0.1000.7), Standard Developer Edition, on Windows, through an on-premises data gateway.
- The login had `SELECT`, `ALTER ANY EXTERNAL MIRROR`, `VIEW DATABASE PERFORMANCE STATE` and `VIEW DATABASE SECURITY STATE`, and no `UNMASK`.
- Fabric changes often. Run the test again before you rely on it for a decision.

## Licence

[MIT](LICENSE)
