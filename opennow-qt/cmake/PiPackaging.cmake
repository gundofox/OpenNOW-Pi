# Invoked only by Packaging.cmake for OPENNOW_PI_FORK. Use a private
# runtime directory, not the official client's executables or libraries.
set(OPENNOW_PI_RUNTIME_DIR "lib/opennow-pi")
set(OPENNOW_PI_DESKTOP_ID "io.github.gundofox.OpenNOWPi")
set(OPENNOW_PI_DEB_VERSION "${OPENNOW_NUMERIC_VERSION}-pi.${OPENNOW_PI_PACKAGE_REVISION}")
set_property(TARGET opennow-qt PROPERTY INSTALL_RPATH "$ORIGIN")
set_property(TARGET opennow-qt PROPERTY INSTALL_RPATH_USE_LINK_PATH FALSE)

# Ship the same SDL3 shared library that the application was built/tested
# against. A distribution's older SDL package may not offer the same ABI.
get_target_property(OPENNOW_PI_SDL_TYPE ${OPENNOW_SDL3_RUNTIME_TARGET} TYPE)
if(NOT OPENNOW_PI_SDL_TYPE STREQUAL "SHARED_LIBRARY")
    message(FATAL_ERROR "The Pi package requires the tested shared SDL3 SDK")
endif()
get_target_property(OPENNOW_PI_SDL_FILE ${OPENNOW_SDL3_RUNTIME_TARGET} IMPORTED_LOCATION_RELEASE)
if(NOT OPENNOW_PI_SDL_FILE)
    get_target_property(OPENNOW_PI_SDL_FILE ${OPENNOW_SDL3_RUNTIME_TARGET} IMPORTED_LOCATION)
endif()
if(NOT EXISTS "${OPENNOW_PI_SDL_FILE}")
    message(FATAL_ERROR "Could not locate the SDL3 shared library in the configured SDK")
endif()
file(REAL_PATH "${OPENNOW_PI_SDL_FILE}" OPENNOW_PI_SDL_FILE)
get_filename_component(OPENNOW_PI_SDL_DIR "${OPENNOW_PI_SDL_FILE}" DIRECTORY)

install(TARGETS opennow-qt RUNTIME DESTINATION "${OPENNOW_PI_RUNTIME_DIR}")
install(PROGRAMS
    "$<TARGET_FILE_DIR:opennow-qt>/opennow-core${OPENNOW_CORE_SUFFIX}"
    "$<TARGET_FILE_DIR:opennow-qt>/opennow-acceptance-verify${OPENNOW_CORE_SUFFIX}"
    "${OPENNOW_STREAMER_BIN_ARTIFACT}"
    DESTINATION "${OPENNOW_PI_RUNTIME_DIR}")
# Deliberately omit the upstream update helper. The fork core also refuses
# all update operations, even if invoked without the desktop launcher.
install(FILES "${OPENNOW_STREAMER_FFI_RUNTIME}" DESTINATION "${OPENNOW_PI_RUNTIME_DIR}")
install(FILES "${OPENNOW_PI_SDL_FILE}" DESTINATION "${OPENNOW_PI_RUNTIME_DIR}"
    RENAME libSDL3.so.0)

install(PROGRAMS packaging/pi/opennow-pi DESTINATION bin)
install(FILES "packaging/pi/${OPENNOW_PI_DESKTOP_ID}.desktop" DESTINATION share/applications)
install(FILES "packaging/pi/${OPENNOW_PI_DESKTOP_ID}.metainfo.xml" DESTINATION share/metainfo)
install(FILES packaging/io.github.opencloudgaming.OpenNOW.svg
    DESTINATION share/icons/hicolor/scalable/apps RENAME "${OPENNOW_PI_DESKTOP_ID}.svg")
foreach(size IN LISTS OPENNOW_APPLICATION_ICON_SIZES)
    install(FILES "packaging/icons/opennow-${size}.png"
        DESTINATION "share/icons/hicolor/${size}x${size}/apps" RENAME "${OPENNOW_PI_DESKTOP_ID}.png")
endforeach()

set(OPENNOW_PI_DOC_DIR "share/doc/opennow-pi")
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../LICENSE"
    DESTINATION "${OPENNOW_PI_DOC_DIR}")
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../LICENSE"
    DESTINATION "${OPENNOW_PI_DOC_DIR}" RENAME copyright)
install(FILES "${OPENNOW_GENERATED_NOTICES}"
    DESTINATION "${OPENNOW_PI_DOC_DIR}" RENAME THIRD_PARTY_NOTICES)
install(DIRECTORY packaging/licenses/ DESTINATION "${OPENNOW_PI_DOC_DIR}")
install(FILES res/fonts/NotoSansKR-OFL.txt DESTINATION "${OPENNOW_PI_DOC_DIR}")
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../docs/pi-performance.md"
    DESTINATION "${OPENNOW_PI_DOC_DIR}")

set(CPACK_GENERATOR "DEB")
set(CPACK_PACKAGING_INSTALL_PREFIX "/usr")
set(CPACK_PACKAGE_NAME "opennow-pi")
set(CPACK_PACKAGE_VENDOR "OpenNOW Pi (community fork)")
set(OPENNOW_PI_MAINTAINER "" CACHE STRING "Public Debian Maintainer name and email")
if(NOT OPENNOW_PI_MAINTAINER MATCHES "^.+ <[^<> ]+@[^<> ]+>$")
    message(FATAL_ERROR "Set OPENNOW_PI_MAINTAINER to a public name and email (see packaging/pi/README.md)")
endif()
set(CPACK_PACKAGE_CONTACT "${OPENNOW_PI_MAINTAINER}")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "OpenNOW Pi - GeForce NOW client with optional Raspberry Pi performance settings")
set(CPACK_PACKAGE_HOMEPAGE_URL "https://github.com/gundofox/OpenNOW-Pi")
set(CPACK_PACKAGE_VERSION "${OPENNOW_PI_DEB_VERSION}")
set(CPACK_PACKAGE_FILE_NAME "opennow-pi_${OPENNOW_PI_DEB_VERSION}_arm64")
# Retain the exact tested private SDL3 binary. The larger debug-symbol
# footprint of the Qt executable is acceptable for this first Pi release.
set(CPACK_STRIP_FILES FALSE)
set(CPACK_DEBIAN_PACKAGE_NAME "opennow-pi")
set(CPACK_DEBIAN_PACKAGE_VERSION "${OPENNOW_PI_DEB_VERSION}")
set(CPACK_DEBIAN_PACKAGE_ARCHITECTURE "arm64")
set(CPACK_DEBIAN_FILE_NAME "${CPACK_PACKAGE_FILE_NAME}.deb")
set(CPACK_DEBIAN_PACKAGE_SECTION "games")
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS TRUE)
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS_PRIVATE_DIRS "${OPENNOW_PI_SDL_DIR}")
# The Qt private-ABI dependencies are added by dpkg-shlibdeps, using the
# actual distribution used to build. The remaining entries cover plugins
# and runtime-loaded hardware/audio libraries.
set(CPACK_DEBIAN_PACKAGE_DEPENDS
    "libqt6core6 (>= 6.8) | libqt6core6t64 (>= 6.8), libqt6gui6 (>= 6.8), libqt6network6 (>= 6.8), libqt6qml6 (>= 6.8), libqt6quick6 (>= 6.8), libqt6quickcontrols2-6 (>= 6.8), libqt6multimedia6 (>= 6.8), qt6-svg-plugins (>= 6.8), qt6-wayland, qml6-module-qtquick, qml6-module-qtquick-controls, qml6-module-qtquick-templates, qml6-module-qtquick-dialogs, qml6-module-qtquick-effects, qml6-module-qtquick-layouts, qml6-module-qtquick-shapes, qml6-module-qtquick-window, qml6-module-qtqml-workerscript, qml6-module-qtmultimedia, libva2, libva-drm2, libvulkan1, libdrm2, libudev1, libasound2t64, libpulse0, ca-certificates")
# Do not set Conflicts, Replaces, Provides or an opennow URL handler.
include(CPack)
