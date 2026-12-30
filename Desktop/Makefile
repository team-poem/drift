# Run from Desktop. For Windows use a MinGW-w64 toolchain with POSIX threads.
PLATFORM ?= linux
OUT ?= ../build/desktop/$(PLATFORM)
INCLUDE ?= ../build/include
CPPFLAGS = -I$(INCLUDE) -I$(OUT) -MMD -MP
CXXFLAGS = -std=c++17 -O2 -Wall -Wextra -pthread
CFLAGS = -std=gnu11 -O2 -Wall -Wno-unused-function
VERIFY = monocypher monocypher-ed25519
UPDATE = updates update_install $(VERIFY)
COMMON = sync app state motion play play_art draw ui readings usage claude_status git_activity sqlite3 $(UPDATE) pixels
ifeq ($(PLATFORM),windows)
CPPFLAGS += -D_USE_MATH_DEFINES
PREFIX ?= x86_64-w64-mingw32-
CXX = $(PREFIX)g++
CC = $(PREFIX)gcc
APP = $(OUT)/Drift.exe
TEST_SUFFIX = .exe
TEST_LINK = -static -lwinhttp -lbcrypt -ladvapi32
HOST = windows resource quota_view
$(INCLUDE)/WebView2.h: webview.py
	python3 webview.py $(INCLUDE)
$(OUT)/quota_view.o $(OUT)/resource.o: $(INCLUDE)/WebView2.h
LINK = -mwindows -municode -static -lgdi32 -luser32 -lshell32 -ladvapi32 -liphlpapi -lshcore -lwinhttp -lole32 -luuid -lcomdlg32 -lwindowscodecs -lbcrypt -lwinmm -lpsapi -lwtsapi32
else
APP = $(OUT)/drift
HOST = linux quota_view
TEST_LINK = $(LINK)
LINK = $(shell pkg-config --libs gtk+-3.0 libcurl x11 xscrnsaver xrandr)
$(OUT)/linux.o $(OUT)/quota_view.o: CPPFLAGS += $(shell pkg-config --cflags gtk+-3.0) -Wno-deprecated-declarations
$(OUT)/update_install.o: CPPFLAGS += $(shell pkg-config --cflags glib-2.0)
$(OUT)/updates.o: CPPFLAGS += $(shell pkg-config --cflags libcurl)
endif
OBJ = $(addprefix $(OUT)/,$(addsuffix .o,$(COMMON) $(HOST)))
.PHONY: all test build-tests
all: $(APP)
$(APP): $(OBJ)
	$(CXX) -s -pthread $^ $(LINK) -o $@
$(OUT):
	mkdir -p $@
$(OUT)/drift_version.h: version.py ../Source/Info.plist | $(OUT)
	python3 -B version.py > $@.tmp
	mv $@.tmp $@
$(OUT)/resource.o: windows.rc windows.manifest Drift.ico $(OUT)/drift_version.h | $(OUT)
	$(PREFIX)windres -I$(OUT) -I$(INCLUDE) windows.rc -O coff -o $@
$(OUT)/%.o: %.cpp $(OUT)/drift_version.h | $(OUT)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c $< -o $@
$(addprefix $(OUT)/,$(addsuffix .o,$(VERIFY))): $(OUT)/%.o: $(INCLUDE)/%.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@
$(OUT)/sqlite3.o: $(INCLUDE)/sqlite3.c | $(OUT)
	$(CC) -O1 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_DQS=0 -c $< -o $@
$(OUT)/pixels.o: pixels.c | $(OUT)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@
$(OUT)/test$(TEST_SUFFIX): $(OUT)/tests.o $(addprefix $(OUT)/,$(addsuffix .o,$(COMMON)))
	$(CXX) -pthread $^ $(TEST_LINK) -o $@
$(OUT)/claude-status-test$(TEST_SUFFIX): $(OUT)/claude_status.o $(OUT)/claude_status_test.o
	$(CXX) -pthread $^ $(TEST_LINK) -o $@
$(OUT)/git-activity-test$(TEST_SUFFIX): $(OUT)/git_activity.o $(OUT)/git_activity_test.o
	$(CXX) -pthread $^ $(TEST_LINK) -o $@
$(OUT)/usage-test$(TEST_SUFFIX): $(OUT)/usage.o $(OUT)/claude_status.o $(OUT)/sqlite3.o $(OUT)/usage_test.o
	$(CXX) -pthread $^ $(TEST_LINK) -o $@
$(OUT)/update-test$(TEST_SUFFIX): $(OUT)/update_test.o $(addprefix $(OUT)/,$(addsuffix .o,$(UPDATE)))
	$(CXX) -pthread $^ $(TEST_LINK) -o $@
build-tests: $(OUT)/update-test$(TEST_SUFFIX) $(OUT)/test$(TEST_SUFFIX) $(OUT)/usage-test$(TEST_SUFFIX) $(OUT)/claude-status-test$(TEST_SUFFIX) $(OUT)/git-activity-test$(TEST_SUFFIX)
test: $(APP) build-tests
	$(APP) --self-test
	$(OUT)/test$(TEST_SUFFIX)
	$(OUT)/usage-test$(TEST_SUFFIX)
	$(OUT)/claude-status-test$(TEST_SUFFIX)
	$(OUT)/git-activity-test$(TEST_SUFFIX)
	$(OUT)/update-test$(TEST_SUFFIX)
-include $(wildcard $(OUT)/*.d)
