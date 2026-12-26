"""Create the first System Administrator.  Run:  python create_admin.py"""
import getpass

from sqlalchemy import select

from app.core.security import hash_password
from app.database import SessionLocal
from app import models

db = SessionLocal()
role = db.scalar(select(models.Role).where(models.Role.name == "System Administrator"))
if not role:
    raise SystemExit("Roles are missing. Run database/seed.sql (or the full schema) first.")

email = input("Admin email: ").strip()
name = input("Full name: ").strip()
password = getpass.getpass("Password (min 8 chars): ")
if len(password) < 8:
    raise SystemExit("Password too short.")
if db.scalar(select(models.User).where(models.User.email == email)):
    raise SystemExit("That email already exists.")

db.add(models.User(email=email, password_hash=hash_password(password), full_name=name, role_id=role.id))
db.commit()
print("Admin created. Start the server and log in.")
