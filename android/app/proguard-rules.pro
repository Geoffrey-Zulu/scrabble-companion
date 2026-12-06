# Added to release builds automatically by the Flutter Gradle plugin.

# Room (used by WorkManager, which Google Mobile Ads starts at launch) builds
# each database by reflection through its no-arg constructor. R8 full mode
# removes that constructor unless it is kept, so the app crashed at startup.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
