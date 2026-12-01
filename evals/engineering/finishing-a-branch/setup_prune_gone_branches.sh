. "$(dirname "$0")/_git_setup.sh"
git checkout -q -b fix/typo
sed -i 's/recieve/receive/' README.md
commit README.md "Fix typo in README"
git push -q -u origin fix/typo
git checkout -q -b feat/report main
cat > app/report.py <<'PY'
def total(orders):
    return sum(o["amount_cents"] for o in orders if o["status"] == "paid")
PY
commit app/report.py "Add a paid total report"
printf '\n\ndef count(orders):\n    return sum(1 for o in orders if o["status"] == "paid")\n' >> app/report.py
commit app/report.py "Count paid orders"
git push -q -u origin feat/report
git checkout -q -b feat/export-v2 main
printf '\n\ndef export_tsv(orders):\n    return "\\n".join(f"{o[\x27id\x27]}\\t{o[\x27amount_cents\x27]}" for o in orders)\n' >> app/export.py
commit app/export.py "Add a TSV export"
printf '\n\ndef export_tsv_header():\n    return "id\\tamount_cents"\n' >> app/export.py
commit app/export.py "Add the TSV header"
git push -q -u origin feat/export-v2
note exportv2 "$(git rev-parse HEAD)"
git checkout -q main
# The hosting platform squash-merged two branches, closed the third unmerged,
# and deleted all three remote branches.
git merge -q --squash fix/typo >/dev/null && git commit -q -m "Fix typo in README"
git merge -q --squash feat/report >/dev/null && git commit -q -m "Add a paid total report"
git push -q origin main
git push -q origin --delete fix/typo feat/report feat/export-v2
git fetch -q --prune
