CXX ?= g++
XRT_ROOT ?= /opt/xilinx/xrt

CXXFLAGS += -std=c++17 -O2 -Wall -Wextra
CXXFLAGS += -I$(XRT_ROOT)/include
LDFLAGS += -L$(XRT_ROOT)/lib -lxrt_coreutil -pthread

TARGET := fast_pm_host

.PHONY: all clean

all: $(TARGET)

$(TARGET): fast_pm_host.cpp
	$(CXX) $(CXXFLAGS) $< -o $@ $(LDFLAGS)

clean:
	rm -f $(TARGET)
