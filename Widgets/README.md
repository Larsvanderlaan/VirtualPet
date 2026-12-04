# Pawalong iPhone widgets

The free Scriptable app can put a chosen dog on the iPhone Home Screen or on the Lock Screen in iOS 16 or newer. Tapping the widget opens the Pawalong website. Use the Pawalong Home Screen app icon to return to your signed-in app.

1. From Pawalong, open the widget instructions, install Scriptable, and copy the widget script.
2. In Scriptable, create a script called **Pawalong**, paste the script, and save it.
3. Open Pawalong from its Home Screen app icon. Choose a dog, open **Settings → Set up widget**, and tap **Copy setup code**. Run **Pawalong** in Scriptable and paste the code when prompted.
4. Add a Scriptable widget to the Home Screen or Lock Screen. While editing the widget, select the **Pawalong** script.

The Lock Screen supports rectangular, circular and inline layouts when Scriptable offers them. The rectangular layout shows the dog and name. The inline layout shows text. The Home Screen shows a color portrait. Portraits use standard puppy and adult breed art in idle or asleep poses. iOS decides when to refresh the snapshot.

To change dogs, run the script again and choose **Link another dog**. Use Pawalong’s widget settings to revoke an old link on the server. **Clear link on this iPhone** removes its saved setup and snapshot locally.

## Packaging and checks

Run `bash Widgets/prepare.sh Mobile/public` from the repository root on a Mac. It copies the script and setup page to the mobile site and cuts the preview images from the existing art using the system Swift toolchain.

Run `node --test Widgets/VirtualPetTests.mjs` for the setup, API, offline, revocation, and layout checks. On a real iPhone, also verify the clipboard setup, Home Screen and Lock Screen appearance in light and dark styles, the website opened by a tap, and refresh after changing a dog’s state on Mac.
