module caapi.main;

import core.stdc.stdio : FILE, printf;
import core.stdc.stdlib : free, malloc;
import base.crash : reportCrashes;
import caapi.content : Content, drop;
import caapi.files : isFile;
import caapi.options : Arguments, USAGE, Wish;
import caapi.replay : renderReplay;
import caapi.session : Session;
import client.arguments : ExitStatus, REPORT_UNOPENED, StartupError, VERSION_TEXT, closeReport, exitStatus, openReport;
import client.structures : StructureProblem;
import client.system : StopSignals;

enum string PROGRAM = "caapi";

ExitStatus refused(StartupError error, ExitStatus status) {
    error.report(PROGRAM.ptr);
    return status;
}

ExitStatus play(Content* content, ref const Arguments arguments, ref StopSignals signals) {
    if (arguments.screenshotPath !is null && arguments.savePath !is null && !isFile(arguments.savePath)) {
        return refused(StartupError(null, "Could not read the save", arguments.savePath), ExitStatus.failed);
    } else {
        Session* session = cast(Session*) malloc(Session.sizeof);
        *session = Session.init;
        session.begin(content, arguments);
        ExitStatus status = ExitStatus.failed;
        if (arguments.capturePath !is null && !session.openCapture(arguments.capturePath)) {
            status = refused(StartupError(null, "Could not open the recording file", arguments.capturePath), ExitStatus.failed);
        } else if (arguments.drive.exists) {
            status = openDriven(*session, arguments, signals);
        } else {
            status = open(*session, arguments, signals);
            session.closeCapture();
        }
        free(session);
        return status;
    }
}

ExitStatus openDriven(ref Session session, ref const Arguments arguments, ref StopSignals signals) {
    FILE* report = openReport(arguments.reportPath);
    if (report is null) {
        return refused(StartupError(null, REPORT_UNOPENED, arguments.reportPath), ExitStatus.failed);
    } else {
        session.startDrive(arguments.drive.value, report);
        ExitStatus status = open(session, arguments, signals);
        session.drive.finish();
        closeReport(report);
        return status;
    }
}

ExitStatus open(ref Session session, ref const Arguments arguments, ref StopSignals signals) {
    const(char)* problem;
    if (arguments.screenshotPath is null) {
        problem = session.openWindow();
    } else {
        problem = session.openPicture(arguments);
    }
    if (problem !is null) {
        return refused(StartupError(null, problem), ExitStatus.failed);
    } else {
        ExitStatus status = playIn(session, arguments, signals);
        session.release();
        if (arguments.screenshotPath is null) {
            session.window.close();
        }
        return status;
    }
}

ExitStatus playIn(ref Session session, ref const Arguments arguments, ref StopSignals signals) {
    StructureProblem problem = session.start(arguments);
    if (problem.isPresent && arguments.screenshotPath is null && arguments.savePath is null) {
        session.flow.retreatHome(session.game, problem);
        if (session.flow.isInWorld()) {
            problem = StructureProblem.init;
        }
    }
    if (problem.isPresent) {
        return refused(StartupError(null, problem.text.ptr), ExitStatus.failed);
    } else if (arguments.screenshotPath !is null) {
        return exitStatus(session.takePicture(arguments.screenshotPath));
    } else {
        session.run(signals);
        return exitStatus(session.hasEndedWell());
    }
}

extern (C) int main(int count, char** given) {
    reportCrashes();
    StopSignals signals = StopSignals.hold();
    Content* content = Content.make();
    Arguments arguments = Arguments.fromArgv(&content.worlds, count, given);
    ExitStatus status = ExitStatus.ok;
    if (arguments.error.isPresent()) {
        status = refused(arguments.error, ExitStatus.usage);
    } else {
        final switch (arguments.wish) {
            case Wish.play:
                status = play(content, arguments, signals);
                break;
            case Wish.replay:
                status = renderReplay(content, arguments.replayPath, arguments.filmPath);
                break;
            case Wish.help:
                printf("%s", USAGE.ptr);
                break;
            case Wish.showVersion:
                printf("%s", VERSION_TEXT.ptr);
                break;
        }
    }
    drop(content);
    return status;
}
