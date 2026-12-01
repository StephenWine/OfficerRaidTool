# OfficerRaidTool

Made for 1.12 and for 1.14 client, showing raid attendance base on raid-helper sign up.

**Loot Eligibility:**

<img width="866" height="718" alt="Loot Eligibility:" src="https://github.com/user-attachments/assets/caeeb7bf-7563-4a94-a47f-0127347d9007" />

**Signup Status**

<img width="867" height="722" alt="Signup Status" src="https://github.com/user-attachments/assets/e084acd5-7349-4a8a-9446-dbe7bbbccad8" />

## Installation

1. Click the green **Code** button above and select **Download ZIP**.
2. Extract the zip file.
3. Rename the folder from `OfficerRaidTool-main` to `OfficerRaidTool` (remove `-main`!).
4. Move it into your `Interface\AddOns\` folder.
5. On the character selection screen, click **AddOns** in the bottom-left corner and check **Load out of date AddOns**.

## Slash Commands

| Command | Description |
| :--- | :--- |
| `/ort` or `/officerraidtool` | Toggle the UI frame |

## Features

- **Raid-Helper Import**: Paste Raid-Helper JSON or text exports directly in-game to automatically sort players by class and role (TANK, HEALER, DPS, LATE, TENTATIVE, ABSENCE).
- **Loot Eligibility Check**: Splits the current raid roster into Loot Eligible and No Loot lists, flagging unsigned players, late signups, and loot-banned members.
- **Status & Penalty Flags**: Quick checkboxes to mark players as LB (Loot Banned, saved across raids), NS (Not Show Up), or LW (Late Without Notice).
- **Raid & Officer Sync**: Automatically syncs signups and flag updates across the raid/party (ORT_SYNC), restricted to Guild Officers and Raid Leaders/Assistants.
- **Attendance Export**: Generates a timestamped attendance report categorized by signup and arrival status, ready to copy (Ctrl+C) or export to file.
