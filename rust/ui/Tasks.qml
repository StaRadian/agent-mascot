import QtQuick
import org.kde.taskmanager as Tasks

Tasks.TasksModel {
    id: tasks
    onActiveTaskChanged: {
        if (checking || !studio.agent || studio.testing || !studio.pops.some(w => w.key !== "idle"))
            return;
        const app = String(data(activeTask, Tasks.AbstractTasksModel.AppId)).toLowerCase();
        if (app.includes(studio.agent) && !app.includes("mascot")) {
            studio.stop();
            studio.idle();
        }
    }
    function activateAgent(agent) {
        for (let i = 0; i < rowCount(); i++) {
            const idx = index(i, 0);
            let app = String(data(idx, Tasks.AbstractTasksModel.AppId)).toLowerCase();
            if (app.includes(agent) && !app.includes("mascot")) {
                requestActivate(idx);
                return;
            }
        }
    }
}
