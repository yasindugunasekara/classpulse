// Owner: Member 4, Export | Lecture topic: Producing data files for transfer over TCP
package com.classpulse.export;

import com.classpulse.engine.AttendanceRecord;
import com.classpulse.engine.Poll;
import com.classpulse.server.nio.ClassSession;

import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;

/** Builds the two CSV reports. Pure functions: no shared state, so any pool thread may call them. */
public final class CsvBuilder {

    private static final DateTimeFormatter DATE =
            DateTimeFormatter.ofPattern("yyyy-MM-dd").withZone(ZoneId.systemDefault());
    private static final DateTimeFormatter TIME =
            DateTimeFormatter.ofPattern("HH:mm:ss").withZone(ZoneId.systemDefault());

    private CsvBuilder() { }

    /** username,date,time,ip,status */
    public static String attendance(ClassSession s, List<AttendanceRecord> records) {
        StringBuilder sb = new StringBuilder();
        sb.append("# ").append(s.moduleCode()).append(" - ").append(s.title()).append(" (join code ").append(s.joinCode()).append(")\n");
        sb.append("username,date,time,ip,status\n");
        for (AttendanceRecord r : records) {
            Instant marked = Instant.ofEpochMilli(r.timeMillis());
            sb.append(esc(r.username())).append(',')
              .append(DATE.format(marked)).append(',')
              .append(TIME.format(marked)).append(',')
              .append(esc(r.ip())).append(',')
              .append(r.status()).append('\n');
        }
        return sb.toString();
    }

    /**
     * One row per option of every poll that was started (polls still in CREATED are left out):
     * pollId,question,option,votes,studentIds,totalVotes,state
     */
    public static String polls(ClassSession s, List<Poll> polls) {
        StringBuilder sb = new StringBuilder();
        sb.append("# ").append(s.moduleCode()).append(" - ").append(s.title()).append(" (join code ").append(s.joinCode()).append(")\n");
        sb.append("pollId,question,option,votes,studentIds,totalVotes,state\n");
        for (Poll p : polls) {
            if (p.state() == Poll.State.CREATED) {
                continue; // never shown to the students
            }
            // Counts come from the same copy as the names, so a row always matches even while voting is open.
            List<List<String>> voters = p.votersByOption();
            int total = 0;
            for (List<String> v : voters) {
                total += v.size();
            }
            for (int i = 0; i < voters.size(); i++) {
                sb.append(p.id()).append(',')
                  .append(esc(p.question())).append(',')
                  .append(esc(p.options().get(i))).append(',')
                  .append(voters.get(i).size()).append(',')
                  .append(esc(String.join("; ", voters.get(i)))).append(',')
                  .append(total).append(',')
                  .append(p.state()).append('\n');
            }
        }
        return sb.toString();
    }

    /** CSV escaping: wrap in quotes if the value contains a comma, quote or newline. */
    static String esc(String v) {
        if (v == null) {
            return "";
        }
        if (v.contains(",") || v.contains("\"") || v.contains("\n")) {
            return "\"" + v.replace("\"", "\"\"") + "\"";
        }
        return v;
    }
}
