# 1. One repo for the app and the server

**Date:** 31 December 2026

**Chosen:** the Flutter app, Java services, infrastructure and plan share one repo.

**Why:** the phone and server share message formats and test cases. With one repo, a change to a message updates both sides in one commit, and CI tests them together.

**Rejected:** separate repos for app and server. They would allow separate releases, but a message change would need two pull requests merged in the right order.

**Cost:** every push runs both the Java and Dart checks.
