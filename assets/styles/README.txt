Template reference images ("image 2" sent to the AI with the guest photo)
=========================================================================

Put one picture per style here, named after the style id, e.g.

  neon_samurai.jpg   viking.png   space_commander.webp

The AI copies the costume, pose, props, backdrop and art style from the
picture and puts the guest's face in. Use clear, high-quality, portrait
(3:4) images with ONE person, centred, upper body visible. Avoid images
of real celebrities and copyrighted characters.

Any picture whose name is not a built-in style id becomes a new
"Event Specials" style named after the file, e.g. "company_mascot.jpg"
shows up as "Company Mascot".

Built-in style ids: see lib/styles/ai_styles.dart (also listed on the
staff screen, with a tick for each style that has a picture).

Pictures can also be copied onto the TV without rebuilding the app:
the staff screen shows the device folder and an adb push command.
