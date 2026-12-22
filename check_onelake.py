"""Check whether protected source values can be read in Fabric.

Queries the SQL analytics endpoint of the mirrored database with your Azure CLI sign-in and changes nothing.
Settings come from environment variables: FABRIC_SQL_ENDPOINT, FABRIC_DATABASE and, optionally, AZURE_SUBSCRIPTION.
Exit code: 0 no protected value is readable, 1 at least one is, 2 the check could not run.
"""
import os
import shutil
import struct
import subprocess
import sys

# (table, column, protection at the source, real values: first snapshot plus the change made by sql/03_change_source.sql)
CPF = {"11122233344", "22233344455", "33344455566"}
SALARY = {"8500.00", "12300.50", "5400.00", "9999.99"}
EMAIL = {"ana.teste@example.com", "bruno.teste@example.com", "carla.teste@example.com", "ana.nova@example.com"}
CHECKS = [
    ("customer_restricted", "cpf", "DENY", CPF),
    ("customer_restricted", "salary", "DENY", SALARY),
    ("customer_masked", "email", "mask", EMAIL),
    ("customer_masked", "cpf", "mask", CPF),
    ("customer_masked", "salary", "mask", SALARY),
]


def verdict(values, real):
    """READABLE if any real value came through, otherwise protected. An empty table proves nothing."""
    if not values:
        return "NO DATA"
    return "READABLE" if any(str(v).strip() in real for v in values) else "protected"


def token():
    az = shutil.which("az")
    if not az:
        raise RuntimeError("Azure CLI not found. Install it and run az login.")
    cmd = [az, "account", "get-access-token", "--resource", "https://database.windows.net/",
           "--query", "accessToken", "-o", "tsv"]
    if os.environ.get("AZURE_SUBSCRIPTION"):
        cmd += ["--subscription", os.environ["AZURE_SUBSCRIPTION"]]
    out = subprocess.run(cmd, capture_output=True, text=True)
    if out.returncode:
        raise RuntimeError(f"Azure CLI could not get a token: {out.stderr.strip()}")
    raw = out.stdout.strip().encode("utf-16-le")
    return struct.pack(f"<I{len(raw)}s", len(raw), raw)


def main():
    import pyodbc

    server, database = os.environ["FABRIC_SQL_ENDPOINT"], os.environ["FABRIC_DATABASE"]
    conn = pyodbc.connect(
        f"Driver={{ODBC Driver 18 for SQL Server}};Server={server},1433;Database={database};Encrypt=yes;",
        attrs_before={1256: token()},  # SQL_COPT_SS_ACCESS_TOKEN
    )
    results = []
    print(f"{'table':<21}{'column':<8}{'source':<8}{'in Fabric':<11}first value")
    for table, column, protection, real in CHECKS:
        rows = conn.execute(f"SELECT {column} FROM dbo.{table} ORDER BY customer_id").fetchall()
        values = [r[0] for r in rows]
        results.append(verdict(values, real))
        print(f"{table:<21}{column:<8}{protection:<8}{results[-1]:<11}{values[0] if values else ''}")
    if "NO DATA" in results:
        return 2
    return 1 if "READABLE" in results else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyError as e:
        print(f"Missing environment variable: {e.args[0]}", file=sys.stderr)
    except Exception as e:  # any failure means the check did not run, never that the data is protected
        print(f"Check did not run: {e}", file=sys.stderr)
    sys.exit(2)
