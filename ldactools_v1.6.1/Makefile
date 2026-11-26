CC ?= cc
AR ?= ar
CFLAGS ?= -O3 -funroll-loops
PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
BUILD_DIR ?= .build

SOURCE_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
BUILD_DIR := $(abspath $(BUILD_DIR))
LDAC_CPPFLAGS := -I$(SOURCE_DIR)/common -I$(SOURCE_DIR)/library \
	-include $(SOURCE_DIR)/library/platform.h
LDAC_CFLAGS := -std=gnu89 -fcommon

LIB_SOURCES := $(wildcard common/*.c library/*.c)
LIB_OBJECTS := $(addprefix $(BUILD_DIR)/,$(LIB_SOURCES:.c=.o))
LIBRARY := $(BUILD_DIR)/libldac.a
TOOLS := asctoldac ldacaddkey ldacaddmask ldacaddtab ldaccalc ldaccheck \
	ldaccomment ldacconv ldacdelkey ldacdeltab ldacdesc ldacfilter \
	ldacjoinkey ldacminmax ldacpaste ldacputxy ldacrenkey ldacrentab \
	ldacsort ldacsplit ldacstats ldactestexist ldactoasc ldactoskycat make_join
PROGRAMS := $(TOOLS) associate make_ssc select_overlaps
BINARIES := $(addprefix $(BUILD_DIR)/bin/,$(PROGRAMS))
EXTRA_SOURCES := $(wildcard associate/*.c make_ssc/*.c select_overlap/*.c)
ALL_SOURCES := $(LIB_SOURCES) $(wildcard tools/*.c) $(EXTRA_SOURCES)
ALL_OBJECTS := $(addprefix $(BUILD_DIR)/,$(ALL_SOURCES:.c=.o))

.DEFAULT_GOAL := all
.PHONY: all install clean
all: $(BINARIES)

$(BUILD_DIR)/%.o: $(SOURCE_DIR)/%.c
	@mkdir -p "$(@D)"
	$(CC) $(CPPFLAGS) $(LDAC_CPPFLAGS) $(CFLAGS) $(LDAC_CFLAGS) -MMD -MP -c "$<" -o "$@"

$(LIBRARY): $(LIB_OBJECTS)
	$(AR) rcs "$@" $^

$(addprefix $(BUILD_DIR)/bin/,$(TOOLS)): $(BUILD_DIR)/bin/%: $(BUILD_DIR)/tools/%.o $(LIBRARY)
	@mkdir -p "$(@D)"
	$(CC) $(LDFLAGS) -o "$@" $(filter-out $(LIBRARY),$^) $(LIBRARY) $(LDLIBS) -lm

$(BUILD_DIR)/bin/ldacfilter: $(BUILD_DIR)/tools/filter.o $(BUILD_DIR)/tools/condition.o
$(BUILD_DIR)/bin/ldaccalc: $(BUILD_DIR)/tools/condition.o

$(BUILD_DIR)/bin/associate: $(BUILD_DIR)/associate/associate.o $(LIBRARY)
	@mkdir -p "$(@D)"
	$(CC) $(LDFLAGS) -o "$@" $^ $(LDLIBS) -lm

$(BUILD_DIR)/bin/make_ssc: $(patsubst %.c,$(BUILD_DIR)/%.o,$(wildcard make_ssc/*.c)) $(LIBRARY)
	@mkdir -p "$(@D)"
	$(CC) $(LDFLAGS) -o "$@" $^ $(LDLIBS) -lm

$(BUILD_DIR)/bin/select_overlaps: $(patsubst %.c,$(BUILD_DIR)/%.o,$(wildcard select_overlap/*.c)) $(LIBRARY)
	@mkdir -p "$(@D)"
	$(CC) $(LDFLAGS) -o "$@" $^ $(LDLIBS) -lm

install: all
	install -d "$(DESTDIR)$(BINDIR)"
	install -m 755 $(BINARIES) "$(DESTDIR)$(BINDIR)/"
	install -d "$(DESTDIR)$(PREFIX)/share/doc/ldactools_v1.6.1"
	install -m 644 LICENSE_not_eclipsetools LICENSE_readmefirst README.md \
		"$(DESTDIR)$(PREFIX)/share/doc/ldactools_v1.6.1/"

clean:
	$(RM) $(ALL_OBJECTS) $(ALL_OBJECTS:.o=.d) $(LIBRARY) $(BINARIES)

-include $(ALL_OBJECTS:.o=.d)
