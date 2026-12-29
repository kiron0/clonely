# Changelog

## 1.0.2

### Changed

- **Updating Clonely**: Clonely now installs new versions itself instead of sending you to the release page. It shows what changed, downloads and checks the new version, then you choose when to restart.
- **Automatic downloads**: Turn on Download updates automatically in About, and new versions are ready when you are. It’s off at first.

### Fixed

- **Update command**: The Terminal command no longer uses the GitHub service that stops answering when many requests come from one network.

## 1.0.1

### Changed

- **Menus**: Sorting, right-click and quick panel menus now match the rest of Clonely. They work with the arrow keys, typing and Esc.
- **Faster clones**: Making or updating a clone takes about a quarter of the time. Duplicating a clone and opening one are quicker too.
- **App search**: Type in New clone to find an app. Press Return to pick the first match.
- **App notes**: New clone now says what works differently in a clone, such as Claude Code or your VS Code extensions. For other apps, it reads what the app itself uses, such as passkeys.
- **Limits**: Each clone’s page now lists what doesn’t work in it. In ChatGPT, that is Skydive, Computer Use, ChatGPT Dot, tasks on this Mac, built-in app tools and push notifications.
- **Update check**: Check for Updates now shows its progress and result in a dialog.
- **Sign-in links**: Settings and each clone’s page now explain that a browser sign-in returns to the copy you used last. Finish it before you switch. Discord links are left to macOS.
- **Discord**: A Discord clone’s page now says that the Dock may show Discord’s own name and icon. Each clone downloads its own copy of Discord, about 2 GB.
- **App updates**: Clones follow the original app, except with Discord. Clonely refreshes only Discord’s launcher, and new versions come from Discord. A Discord clone’s page now says so.

### Fixed

- **Moved clones**: If you move a clone out of your Applications folder, Clonely no longer lists its data as left over from a deleted clone. Settings now shows it under “Clone not found”.
- **Duplicates and backups**: Copies of Claude and ChatGPT clones keep their linked files, such as plugin skills, and their settings point to their own folder. Make a new backup to include this.
- **Update limit**: Clonely no longer uses the GitHub service that stopped answering when many requests came from one network.
- **ChatGPT clones growing**: ChatGPT left copies of its helper apps in a clone every time it opened, and Clonely counted them as your data. Opening a clone no longer adds any, and backups and duplicates skip the old ones. Clicking Skydive in a clone can still leave one.
- **Sort by data size**: The apps now change order too, with the largest first. Before, only clones of the same app moved.
- **Open dialogs**: Pressing ⌘N or dropping an app no longer replaces a dialog you’re filling in.
- **Menu commands**: New Clone, Duplicate, Back Up and Delete now open the Clonely window if it’s closed.
- **Apps that can’t be cloned**: Clonely gives the right reason for browsers and App Store apps, and suggests a browser profile for a second account.
- **Older Discord app**: Clonely now recognizes Discord’s older Mac app and tells you to download Discord again from its website, because updating it doesn’t help.
- **Unfinished deletes**: If a clone’s data can’t be moved to the Trash, you can use that data again in a new clone.
- **Clonely itself**: Dropping Clonely onto its own window now explains that it can’t clone itself.

## 1.0.0

### Initial release

- **Separate accounts**: Run supported apps side by side with a separate sign-in, settings and data folder for each clone. The original app stays untouched.
- **App compatibility**: Pick an app on your Mac or drag it into Clonely. If you can’t clone it, Clonely explains why.
- **Names and icons**: Give each clone a name and choose the original icon, a custom image or a badge with a letter, number or emoji.
- **Overview and menu bar**: See which clones are running and open, show or quit them. Set a keyboard shortcut to open the menu bar panel.
- **Discord**: Run multiple accounts in the stable Discord desktop app. Use the clone names in Clonely to tell them apart when the Dock shows the same Discord icon.
- **Sign-in links**: Choose which copy opens sign-in links for apps that support link routing.
- **App updates**: When you update the original app, Clonely refreshes its clones the next time you open them.
- **Backups and duplicates**: Duplicate a clone with its settings and sign-in, or save a password-protected backup to restore later. You can store the password in Keychain.
- **Storage and privacy**: Check how much space each clone uses. When you delete a clone, keep its data for later or move it to the Trash.
