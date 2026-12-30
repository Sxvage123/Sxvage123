# 06: Saving
Player data with session locking, retries, autosave, versioned migrations and save on shutdown. If loading fails, never overwrite.
**Done when:** tests cover a crash mid-session, two servers fighting over one player, DataStore outages, corrupted data, and quick leave-and-rejoin.
