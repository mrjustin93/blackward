# Working together

Use Godot 4.7.2 Standard and keep the original v0.5.1 release folders as backups.
The active development source for this repository is the repository root.

1. Get collaborator access from the owner, or fork this public repository.
2. Pull the latest `main` before starting work.
3. Create a short feature branch, such as `git switch -c improve-ward-lighting`.
4. Coordinate which scripts or assets each person is editing to reduce merge conflicts.
5. Open the project in Godot, run it, and run the checks relevant to your change.
6. Commit the source and submit a pull request to `main`, with what changed and how it was checked.

Keep `.gd.uid` and asset `.import` sidecars. Do not commit `.godot/`, exported games,
credentials, or local logs. Avoid renaming or moving assets outside Godot unless you
also fix resource references and confirm that a fresh import works.

For visual changes, include a screenshot or short clip and check the dark gameplay
view. For input changes, verify keyboard/mouse, supported Xbox controls, hot swap,
and the flight-controller filter. Automated input checks use simulated devices.

Preserve CREDITS.txt and original model notices. Record sources, licenses, and
modifications for any new third-party assets. Discuss major gameplay or art direction
changes with the owner before implementing them.
