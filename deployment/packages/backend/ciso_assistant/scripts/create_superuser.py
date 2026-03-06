"""Utility to create a Django superuser from environment variables.

This module is designed to be executed through ``manage.py shell`` so that the
Django context is already initialised. Credentials are read from the following
environment variables:

* ``DJANGO_SUPERUSER_EMAIL`` (required)
* ``DJANGO_SUPERUSER_PASSWORD`` (required)
* ``DJANGO_SUPERUSER_FIRST_NAME`` (optional)
* ``DJANGO_SUPERUSER_LAST_NAME`` (optional)
"""

from __future__ import annotations

import os

from django.contrib.auth import get_user_model


def run() -> None:
    email = (os.environ.get("DJANGO_SUPERUSER_EMAIL") or "").strip()
    password = os.environ.get("DJANGO_SUPERUSER_PASSWORD") or ""
    first_name = os.environ.get("DJANGO_SUPERUSER_FIRST_NAME") or ""
    last_name = os.environ.get("DJANGO_SUPERUSER_LAST_NAME") or ""

    if not email or not password:
        raise ValueError(
            "DJANGO_SUPERUSER_EMAIL and DJANGO_SUPERUSER_PASSWORD must be provided"
        )

    User = get_user_model()

    if User.objects.filter(email=email).exists():
        print(f"Superuser '{email}' already exists. Skipping creation.")
        return

    User.objects.create_superuser(
        email=email,
        password=password,
        first_name=first_name,
        last_name=last_name,
    )
    print(f"Superuser '{email}' created successfully.")


if __name__ == "__main__":
    run()
