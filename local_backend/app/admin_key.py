from __future__ import annotations

from .config import settings
from .routes.admin import get_or_create_local_admin_key


def main() -> None:
    key, source = get_or_create_local_admin_key(settings)
    print(f"Admin Dashboard URL : http://127.0.0.1:8000/admin")
    print(f"Admin Key Source    : {source}")
    print(f"Admin Access Key    : {key}")


if __name__ == "__main__":
    main()
