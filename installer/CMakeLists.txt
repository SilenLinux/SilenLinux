cmake_minimum_required(VERSION 3.22)
project(SilenInstaller LANGUAGES CXX)
find_package(Qt6 REQUIRED COMPONENTS Widgets)
qt_standard_project_setup()
qt_add_executable(silen-installer
    main.cpp
    state.cpp
    region.cpp
    backend.cpp
    theme.cpp
    pages.cpp
    window.cpp
    state.h
    backend.h
    theme.h
    pages.h
    window.h)
target_compile_features(silen-installer PRIVATE cxx_std_20)
target_compile_options(silen-installer PRIVATE -Wall -Wextra)
target_link_libraries(silen-installer PRIVATE Qt6::Widgets)
qt_add_resources(silen-installer artwork PREFIX "/" FILES artwork/installer-pic.png artwork/silen.svg)
install(TARGETS silen-installer DESTINATION bin)
install(PROGRAMS install-system DESTINATION libexec/silen)
install(FILES silen-installer.desktop DESTINATION share/applications)
install(FILES artwork/silen.svg DESTINATION share/icons/hicolor/scalable/apps)
