# OpenNOW Pi 1.0.8-pi.2 — clean-install launcher hotfix

The initial pi.1 release was downloaded from GitHub and installed successfully
on a clean Raspberry Pi OS 64-bit Trixie desktop. APT installed 17 additional
runtime dependencies with no upgrades or removals. The initial menu launch
failed because Qt attempted to open an unversioned Vulkan library name.
The installed `libvulkan1` provided the versioned library
`/usr/lib/aarch64-linux-gnu/libvulkan.so.1`, but the unversioned development
symlink was not present.

Using `QT_VULKAN_LIB=/usr/lib/aarch64-linux-gnu/libvulkan.so.1` resolved
launching. Login, 1080p60 HEVC hardware decode, selectable performance modes,
settings persistence, video smoothness and mouse responsiveness were then
reported successful on the fresh installation.

The pi.2 package launcher automatically specifies the runtime library when
it exists and no nonempty override is supplied. No developer package or
global system symlink is required, and no application binary or performance
algorithm changes in this release. Package revision increments to pi.2.

See [packaging instructions](../opennow-qt/packaging/pi/README.md) for
the launcher-only verified respin from pi.1 and the full source rebuild.
The pi.2 package upgrade, normal menu launch and gameplay retest passed
on the clean Raspberry Pi OS installation. Fresh-machine source rebuild
qualification remains pending.
