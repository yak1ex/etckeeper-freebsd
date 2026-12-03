/* Wait for the complete command subtree without changing its terminal group. */
#include <sys/types.h>
#include <sys/procctl.h>
#include <sys/wait.h>
#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static volatile sig_atomic_t interrupted;

static void
remember_signal(int sig)
{
	interrupted = sig;
}

static void
record(const char *directory, const char *name, long value)
{
	char path[PATH_MAX];
	FILE *stream;
	int fd;

	if (snprintf(path, sizeof(path), "%s/%s", directory, name) >= (int)sizeof(path))
		errx(125, "transaction path too long");
	if ((fd = open(path, O_WRONLY | O_CREAT | O_EXCL, 0600)) == -1)
		err(125, "create %s", name);
	if ((stream = fdopen(fd, "w")) == NULL)
		err(125, "fdopen %s", name);
	if (fprintf(stream, "%ld\n", value) < 0 || fclose(stream) != 0)
		err(125, "write %s", name);
}

int
main(int argc, char **argv)
{
	struct sigaction action = { .sa_handler = remember_signal };
	pid_t child, waited;
	int status, result = 125, child_reaped = 0;

	if (argc < 3)
		errx(125, "usage: portmaster-run state-directory command [arguments ...]");
	if (procctl(P_PID, 0, PROC_REAP_ACQUIRE, NULL) == -1)
		err(125, "acquire process reaper");
	if (signal(SIGCHLD, SIG_DFL) == SIG_ERR)
		err(125, "reset child signal disposition");
	/* portmaster kills peers whose ps arguments contain its own full path. */
	setproctitle("etckeeper transaction supervisor");
	sigemptyset(&action.sa_mask);
	if (sigaction(SIGHUP, &action, NULL) == -1 ||
	    sigaction(SIGINT, &action, NULL) == -1 ||
	    sigaction(SIGTERM, &action, NULL) == -1)
		err(125, "install signal handlers");
	record(argv[1], "supervisor-pid", (long)getpid());
	if ((child = fork()) == -1)
		err(125, "fork command");
	if (child == 0) {
		signal(SIGHUP, SIG_DFL);
		signal(SIGINT, SIG_DFL);
		signal(SIGTERM, SIG_DFL);
		execv(argv[2], argv + 2);
		err(127, "exec command");
	}
	for (;;) {
		waited = waitpid(-1, &status, 0);
		if (waited == -1) {
			if (errno == EINTR)
				continue;
			if (errno == ECHILD)
				break;
			err(125, "wait for command subtree");
		}
		if (waited == child) {
			child_reaped = 1;
			if (WIFEXITED(status))
				result = WEXITSTATUS(status);
			else if (WIFSIGNALED(status))
				result = 128 + WTERMSIG(status);
		}
	}
	if (!child_reaped)
		errx(125, "command status was not observed");
	if (interrupted != 0)
		result = 128 + interrupted;
	/* Absence of this proof prevents finalization if the supervisor is killed. */
	record(argv[1], "writers-stopped", result);
	return (result);
}
