# Sync transcripts to OneDrive or SharePoint

Recordme can save every finished transcript into a folder automatically. If that folder is synced by OneDrive (or iCloud Drive, Dropbox), the files appear in the cloud without Recordme connecting to anything itself.

## Set up (OneDrive for Business / SharePoint)

1. Install and sign in to the **OneDrive** app for Mac with your work account. Your files appear in Finder under **Locations > OneDrive - <your company>** (on disk: `~/Library/CloudStorage/OneDrive-<company>`).
2. Make sure the target folder is available on the Mac:
   * A folder in **your own OneDrive** (for example `recordme`) is already there.
   * A folder in a **SharePoint site or Teams channel**: open it in the browser and click **Sync** or **Add shortcut to My files**; it then shows up in Finder.
3. In Recordme: **Settings > Auto-export > Choose…**, pick that folder, and tick the formats you want (Markdown by default).
4. Optional: **Export all existing transcripts now** to copy earlier recordings.

From then on, each transcript is written when it finishes and rewritten if you rename the recording or a speaker.

## File names

`2026-12-02 1405 Weekly sync [a1b2c3d4].md`: local start time, title, and a short recording id. The id lets Recordme replace its own earlier file after a rename instead of creating duplicates. Deleting a recording in Recordme never deletes exported files.

## Privacy

Files in a synced folder are uploaded by OneDrive and governed by your organisation's Microsoft 365 policies (sharing, retention, access). Audio is exported only if you tick **Also save the audio**.
