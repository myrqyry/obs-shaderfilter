// Real libobs regression: video_tick must never render a zero-sized target.
#include <obs.h>
#include <obs-module.h>
#include <graphics/graphics.h>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <thread>

static std::atomic<unsigned> width{0}, height{0}, ticks{0}, badDraws{0}, validDraws{0};
static const char *name(void *) { return "Zero-size tick fixture"; }
static void *create(obs_data_t *, obs_source_t *) { return &width; }
static void destroy(void *) {}
static uint32_t get_width(void *) { return width.load(); }
static uint32_t get_height(void *) { return height.load(); }
static void tick(void *, float) { ++ticks; }
static void draw(void *, gs_effect_t *) {
    if (!gs_get_context()) ++badDraws;
    else ++validDraws;
}
static bool waitTicks(unsigned count) {
    const auto target=ticks.load()+count;
    auto end=std::chrono::steady_clock::now()+std::chrono::seconds(3);
    while(ticks.load()<target && std::chrono::steady_clock::now()<end)
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    return ticks.load()>=target;
}
int main(int argc, char **argv) {
    if (argc != 3 || !obs_startup("en-US", nullptr, nullptr)) return 2;
    obs_video_info v{};
    v.graphics_module="libobs-opengl";
    v.fps_num=30; v.fps_den=1;
    v.base_width=v.output_width=64;
    v.base_height=v.output_height=64;
    v.output_format=VIDEO_FORMAT_RGBA; v.scale_type=OBS_SCALE_DISABLE;
    if(obs_reset_video(&v)!=OBS_VIDEO_SUCCESS){obs_shutdown();return 2;}
    obs_source_info fixture{};
    fixture.id="shaderfilter_zero_size_fixture";
    fixture.type=OBS_SOURCE_TYPE_INPUT;
    fixture.output_flags=OBS_SOURCE_VIDEO|OBS_SOURCE_CUSTOM_DRAW;
    fixture.get_name=name;fixture.create=create;fixture.destroy=destroy;
    fixture.get_width=get_width;fixture.get_height=get_height;
    fixture.video_tick=tick;fixture.video_render=draw;
    obs_register_source(&fixture);
    obs_module_t*module=nullptr;
    if(obs_open_module(&module,argv[1],argv[2])!=MODULE_SUCCESS||!obs_init_module(module)){
        obs_shutdown();return 3;
    }
    auto*src=obs_source_create(fixture.id,"fixture",nullptr,nullptr);
    auto*filter=obs_source_create("shader_filter","test filter",nullptr,nullptr);
    if(!src||!filter){if(src)obs_source_release(src);if(filter)obs_source_release(filter);obs_shutdown();return 4;}
    obs_source_filter_add(src,filter);
    obs_source_inc_showing(src);
    // Cover both dimensions independently, and both filter enable states.
    bool ticked=waitTicks(8);
    obs_source_set_enabled(filter,false);
    width=64; height=0;
    ticked=waitTicks(8)&&ticked;
    obs_source_set_enabled(filter,true);
    width=0; height=64;
    ticked=waitTicks(8)&&ticked;
    const auto invalid=badDraws.load();
    // Once dimensions recover, the ordinary render path must still run.
    width=64;height=64;
    ticked=waitTicks(5)&&ticked;
    obs_enter_graphics();
    auto*target=gs_texrender_create(GS_RGBA,GS_ZS_NONE);
    if(target&&gs_texrender_begin(target,64,64)){
        gs_ortho(0,64,0,64,-100,100);
        obs_source_video_render(src);
        gs_texrender_end(target);
    }
    if(target)gs_texrender_destroy(target);
    obs_leave_graphics();
    const auto valid=validDraws.load();
    obs_source_dec_showing(src);
    obs_source_filter_remove(src,filter);
    obs_source_release(filter);obs_source_release(src);
    obs_shutdown();
    std::printf("ZERO_SIZE_TICK: ticks=%u invalid_draws=%u recovery_draws=%u\n",ticks.load(),invalid,valid);
    return ticked&&invalid==0&&valid>0?0:1;
}
