from flask import Blueprint, render_template, abort
from .auth import current_user
from .db import query

bp = Blueprint("reports", __name__)

@bp.route("/reports")
def list_reports():
    user = current_user()
    if user.role == "admin":
        rows = query("SELECT * FROM reports WHERE deleted_at IS NULL")
    else:
        rows = query("SELECT * FROM reports WHERE deleted_at IS NULL AND team_id = ?", user.team_id)
    return render_template("reports.html", reports=rows)
