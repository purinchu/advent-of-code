TARGET := microwave

all: $(TARGET)

$(TARGET): $(TARGET).cr
	crystal build $<

clean:
	rm -f $(TARGET)

.PHONY: all
