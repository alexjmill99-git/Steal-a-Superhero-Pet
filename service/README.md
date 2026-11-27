# Studio hierarchy snapshots

Use this optional tool to look up Studio-authored instances in the current place. Each manual export records the name, class and children of objects in Workspace, ReplicatedStorage, ServerStorage, StarterGui and StarterPack. The exporter skips Rojo's Shared and Packages trees, cameras and terrain. It reads the hierarchy in Studio Edit mode after Rojo has synced the project's marker.

From the repository root, build the local plugin and start the receiver. Go 1.22 or newer is required.

```powershell
New-Item -ItemType Directory -Force build | Out-Null
rojo build service/plugin.project.json -o build/SuperheroPetSnapshot.rbxmx
go -C service run .
```

Copy the built model to Studio's local Plugins folder and restart Studio to load it. Open the project's place, select **Superhero Pet → Snapshot**, and allow the plugin to contact the loopback service if prompted. The receiver listens on `127.0.0.1:7791`. A successful export replaces `build/datamodel.snapshot.json` with the current tree. Stop the receiver with Ctrl+C.
