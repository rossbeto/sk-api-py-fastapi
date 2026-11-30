"""items: the table behind GET /api/v1/items, with the family's three seed rows.

Revision ID: 0001
Revises:
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0001"
down_revision: str | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

# The same seed in every api-* template (templates/_fragments/apifam/db/items-seed.txt); the contract test checks it.
SEED = ["apple", "banana", "cherry"]


def upgrade() -> None:
    items = op.create_table(
        "items",
        sa.Column("id", sa.BigInteger, sa.Identity(), primary_key=True),
        sa.Column("name", sa.Text, nullable=False, unique=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.bulk_insert(items, [{"name": name} for name in SEED])


def downgrade() -> None:
    op.drop_table("items")
