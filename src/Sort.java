import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;

public class Sort {
    public static void main(String[] args) throws IOException {
        var input = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        var lines = new ArrayList<String>();
        String line;
        while ((line = input.readLine()) != null) {
            lines.add(line);
        }

        lines.sort(null); // Natural String order.

        var output = new BufferedWriter(new OutputStreamWriter(System.out, StandardCharsets.UTF_8));
        for (String value : lines) {
            output.write(value);
            output.newLine();
        }
        output.flush();
    }
}
