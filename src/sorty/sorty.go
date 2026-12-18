package main

import (
	"bufio"
	"fmt"
	"log"
	"os"

	"github.com/jfcg/sorty/v2"
)

func main() {
	sorty.MaxGor = 1 // single goroutine sort

	lines := []string{}
	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 256*1024), 100*1024*1024)

	for scanner.Scan() {
		lines = append(lines, scanner.Text())
	}
	if err := scanner.Err(); err != nil {
		log.Fatal(err)
	}

	sorty.SortSlice(lines)

	for _, line := range lines {
		fmt.Println(line)
	}
}
