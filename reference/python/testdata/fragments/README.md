# Test data for `reference/python/test_fragments.py`

Small copies of the shared documents: the real headings and tables, with a
few real rows each. The tests copy this folder to a scratch folder and let
`reference/python/fragments.py` put fragments into the copies. They are not
kept current with the real documents; one test checks that the table headers
still match.

In the tests this file also stands for the repository's `README.md`.
